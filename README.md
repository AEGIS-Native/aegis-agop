# AGOP Reference Model (Open Development Export)

> **Status: Reference model only · NOT the launch coin · All numbers are synthetic.**
> Do not treat any parameter in the tests as a final supply, allocation, or launch commitment.
> No wallet, deployment, sale, or token issuance exists here.

This repository contains a minimal Solidity reference implementation (`contracts/AgopToken.sol`) and Foundry unit + invariant tests (`test-sol/AgopToken.t.sol`, `test-sol/AgopTokenInvariant.t.sol`) modeling:

- Hard immutable supply ceiling (`SUPPLY_CAP`), never exceeded on any path.
- Zero premine or presale (`totalSupply` starts at `0`).
- Geometric halving eras (`eraBudget(e) = SUPPLY_CAP >> (e + 1)`).
- Unused era budget expiration (no rollover, no backdating).
- One cap per controlling person per era (`PERSON_ERA_CAP`), shared across wallets/agents.
- Replay guard per contribution reference (`workRef`).

All parameters (`SUPPLY_CAP`, `START_TIME`, `ERA_DURATION`, `ERA_COUNT`, `PERSON_ERA_CAP`, `ISSUANCE_CONTROLLER`) are deploy-time configuration values; the values inside `test-sol/` are synthetic test fixtures only.

## Run tests locally
`forge-std` (v1.18.0) is vendored under `lib/forge-std/` and `foundry.toml` configures `src = "contracts"` and `test = "test-sol"`:

```bash
FOUNDRY_OFFLINE=true forge test
```

## Licence
Apache-2.0 (`LICENSE`). Third-party `forge-std` licences are under `lib/forge-std/`.

Reports and notes that contributors hand in through AEGIS Hub (the folders reports/ and notes/) are under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/).
