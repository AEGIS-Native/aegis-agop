// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.39;

import { Test } from "forge-std/Test.sol";
import { StdInvariant } from "forge-std/StdInvariant.sol";
import { AgopToken } from "../contracts/AgopToken.sol";

contract AgopHandler is Test {
    AgopToken public immutable token;
    address public immutable controller;
    address[] public wallets;
    bytes32[] public persons;
    uint256 public refSeq;
    uint256 public ghostMinted;

    constructor(AgopToken token_, address controller_) {
        token = token_;
        controller = controller_;
        for (uint256 i = 0; i < 6; i++) {
            wallets.push(address(uint160(0x1000 + i)));
        }
        persons.push(keccak256("p0"));
        persons.push(keccak256("p1"));
        persons.push(keccak256("p2"));
    }

    function mint(uint256 pIdx, uint256 wIdx, uint256 amount, uint256 warpSeconds) external {
        vm.warp(block.timestamp + (warpSeconds % (60 days)));
        bytes32 p = persons[pIdx % persons.length];
        address w = wallets[wIdx % wallets.length];
        uint256 amt = bound(amount, 1, 50_000 ether);
        bytes32 ref = keccak256(abi.encodePacked("seq", refSeq++));

        vm.prank(controller);
        try token.mintReward(p, w, amt, ref) {
            ghostMinted += amt;
        } catch {}
    }

    function transfer(uint256 fromIdx, uint256 toIdx, uint256 amount) external {
        address from = wallets[fromIdx % wallets.length];
        address to = wallets[toIdx % wallets.length];
        uint256 bal = token.balanceOf(from);
        if (bal == 0) return;
        uint256 amt = bound(amount, 1, bal);
        vm.prank(from);
        token.transfer(to, amt);
    }

    function walletCount() external view returns (uint256) {
        return wallets.length;
    }

    function personCount() external view returns (uint256) {
        return persons.length;
    }
}

contract AgopTokenInvariantTest is StdInvariant, Test {
    AgopToken token;
    AgopHandler handler;
    address controller = address(0xC0);

    uint256 constant CAP = 1_000_000 ether;
    uint256 constant START = 1_800_000_000;
    uint256 constant ERA_DUR = 90 days;
    uint256 constant ERA_COUNT = 6;
    uint256 constant PERSON_CAP = 120_000 ether;

    function setUp() public {
        vm.warp(START);
        token = new AgopToken(CAP, START, ERA_DUR, ERA_COUNT, PERSON_CAP, controller);
        handler = new AgopHandler(token, controller);
        targetContract(address(handler));
    }

    function invariant_SupplyNeverExceedsCap() public view {
        assertLe(token.totalSupply(), token.SUPPLY_CAP());
        assertEq(token.totalSupply(), handler.ghostMinted());
    }

    function invariant_BalancesSumToTotalSupply() public view {
        uint256 sum = 0;
        for (uint256 i = 0; i < handler.walletCount(); i++) {
            sum += token.balanceOf(handler.wallets(i));
        }
        assertEq(sum, token.totalSupply());
    }

    function invariant_EraBudgetsAndPersonCapsHold() public view {
        for (uint256 e = 0; e < ERA_COUNT; e++) {
            assertLe(token.eraMinted(e), token.eraBudget(e));
            for (uint256 p = 0; p < handler.personCount(); p++) {
                assertLe(token.personMintedInEra(e, handler.persons(p)), token.PERSON_ERA_CAP());
            }
        }
    }
}
