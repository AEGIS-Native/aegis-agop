// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.39;

/// @title AgopToken — AEGIS Open Proof-of-Contribution Token (local/config-driven, no backdoors)
/// @notice Implements these rules:
///         - Immutable hard SUPPLY_CAP (never exceeded on any path)
///         - Halving eras: eraBudget(e) = SUPPLY_CAP >> (e + 1) for e < ERA_COUNT
///           (mathematically guaranteed sum <= SUPPLY_CAP for all SUPPLY_CAP, ERA_COUNT)
///         - Unused era budget EXPIRES when the era ends (no rollover, no backdating)
///         - One cap per controlling person per era (PERSON_ERA_CAP), shared across all wallets/agents
///         - Work-reference replay guard (usedWorkRef[workRef] = true)
///         - Zero admin backdoor: immutable ISSUANCE_CONTROLLER, no pause, no freeze, no owner mint, no upgrade proxy
///         - All parameters are supplied at deployment (zero hardcoded mainnet addresses/values)
contract AgopToken {
    // --- Errors ---
    error ZeroAddress();
    error ZeroAmount();
    error ZeroId();
    error InvalidConfig();
    error Unauthorized();
    error ErasNotStarted();
    error ErasEnded();
    error WorkAlreadyMinted();
    error EraBudgetExceeded();
    error PersonCapExceeded();
    error SupplyCapExceeded();
    error InsufficientBalance();
    error InsufficientAllowance();

    // --- ERC-20 Metadata ---
    string public constant name = "AEGIS Contribution Token";
    string public constant symbol = "AGOP";
    uint8 public constant decimals = 18;

    // --- Immutable Issuance Rules (config at deploy) ---
    uint256 public immutable SUPPLY_CAP;
    uint256 public immutable START_TIME;
    uint256 public immutable ERA_DURATION;
    uint256 public immutable ERA_COUNT;
    uint256 public immutable PERSON_ERA_CAP;
    address public immutable ISSUANCE_CONTROLLER;

    // --- ERC-20 State ---
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    // --- Issuance Accounting ---
    mapping(uint256 => uint256) public eraMinted;
    mapping(uint256 => mapping(bytes32 => uint256)) public personMintedInEra;
    mapping(bytes32 => bool) public usedWorkRef;

    // --- Events ---
    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event RewardMinted(
        uint256 indexed era,
        bytes32 indexed personId,
        address indexed to,
        bytes32 workRef,
        uint256 amount
    );

    constructor(
        uint256 supplyCap_,
        uint256 startTime_,
        uint256 eraDuration_,
        uint256 eraCount_,
        uint256 personEraCap_,
        address issuanceController_
    ) {
        if (supplyCap_ == 0 || eraDuration_ == 0 || personEraCap_ == 0) revert InvalidConfig();
        if (eraCount_ == 0 || eraCount_ > 32) revert InvalidConfig();
        if (issuanceController_ == address(0)) revert ZeroAddress();
        if (personEraCap_ > supplyCap_) revert InvalidConfig();

        SUPPLY_CAP = supplyCap_;
        START_TIME = startTime_;
        ERA_DURATION = eraDuration_;
        ERA_COUNT = eraCount_;
        PERSON_ERA_CAP = personEraCap_;
        ISSUANCE_CONTROLLER = issuanceController_;
    }

    // --- Era Views ---

    /// @notice Budget for a given halving era: SUPPLY_CAP >> (era + 1).
    ///         Returns 0 for eras >= ERA_COUNT. Sum across all eras is strictly <= SUPPLY_CAP.
    function eraBudget(uint256 era) public view returns (uint256) {
        if (era >= ERA_COUNT) return 0;
        return SUPPLY_CAP >> (era + 1);
    }

    /// @notice Returns the current active era index based on block.timestamp.
    ///         Reverts if issuance has not started yet or all eras have ended.
    function currentEra() public view returns (uint256) {
        if (block.timestamp < START_TIME) revert ErasNotStarted();
        uint256 era = (block.timestamp - START_TIME) / ERA_DURATION;
        if (era >= ERA_COUNT) revert ErasEnded();
        return era;
    }

    /// @notice Remaining mintable budget for the given era at the current timestamp.
    ///         Unused budget from past eras returns 0 (expired). Future eras also return 0.
    function eraRemaining(uint256 era) external view returns (uint256) {
        if (block.timestamp < START_TIME) return 0;
        uint256 active = (block.timestamp - START_TIME) / ERA_DURATION;
        if (era != active || era >= ERA_COUNT) return 0;
        uint256 budget = eraBudget(era);
        uint256 minted = eraMinted[era];
        return minted >= budget ? 0 : budget - minted;
    }

    /// @notice Remaining mintable amount for a controlling person in the current era.
    function personRemaining(bytes32 personId) external view returns (uint256) {
        if (block.timestamp < START_TIME) return 0;
        uint256 era = (block.timestamp - START_TIME) / ERA_DURATION;
        if (era >= ERA_COUNT) return 0;
        uint256 used = personMintedInEra[era][personId];
        return used >= PERSON_ERA_CAP ? 0 : PERSON_ERA_CAP - used;
    }

    // --- Issuance ---

    /// @notice Mint a verified contribution reward inside the active halving era.
    /// @dev Enforces: controller auth, non-zero inputs, workRef replay protection,
    ///      active era bounds, era budget, per-person era cap, and global SUPPLY_CAP.
    function mintReward(
        bytes32 personId,
        address to,
        uint256 amount,
        bytes32 workRef
    ) external returns (uint256 era) {
        if (msg.sender != ISSUANCE_CONTROLLER) revert Unauthorized();
        if (to == address(0)) revert ZeroAddress();
        if (personId == bytes32(0) || workRef == bytes32(0)) revert ZeroId();
        if (amount == 0) revert ZeroAmount();
        if (usedWorkRef[workRef]) revert WorkAlreadyMinted();

        era = currentEra();

        uint256 newEraMinted = eraMinted[era] + amount;
        if (newEraMinted > eraBudget(era)) revert EraBudgetExceeded();

        uint256 newPersonMinted = personMintedInEra[era][personId] + amount;
        if (newPersonMinted > PERSON_ERA_CAP) revert PersonCapExceeded();

        uint256 newTotal = totalSupply + amount;
        if (newTotal > SUPPLY_CAP) revert SupplyCapExceeded();

        // Effects before any external event (pure ERC-20, no external calls).
        usedWorkRef[workRef] = true;
        eraMinted[era] = newEraMinted;
        personMintedInEra[era][personId] = newPersonMinted;
        totalSupply = newTotal;
        balanceOf[to] += amount;

        emit Transfer(address(0), to, amount);
        emit RewardMinted(era, personId, to, workRef, amount);
    }

    // --- Standard ERC-20 ---

    function transfer(address to, uint256 value) external returns (bool) {
        _transfer(msg.sender, to, value);
        return true;
    }

    function approve(address spender, uint256 value) external returns (bool) {
        if (spender == address(0)) revert ZeroAddress();
        allowance[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            if (allowed < value) revert InsufficientAllowance();
            unchecked {
                allowance[from][msg.sender] = allowed - value;
            }
        }
        _transfer(from, to, value);
        return true;
    }

    function _transfer(address from, address to, uint256 value) internal {
        if (to == address(0)) revert ZeroAddress();
        uint256 bal = balanceOf[from];
        if (bal < value) revert InsufficientBalance();
        unchecked {
            balanceOf[from] = bal - value;
            balanceOf[to] += value;
        }
        emit Transfer(from, to, value);
    }
}
