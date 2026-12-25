# Pinned tools

Local offline build/test references:

| What | Version | From | sha256 |
|---|---|---|---|
| Foundry (`forge`, `anvil`) | v1.11.0 (commit `a85487150c92`) | https://github.com/foundry-rs/foundry/releases/download/v1.11.0/foundry_v1.11.0_linux_amd64.tar.gz | `efd0d8fedb6d8d07c33a66ce3743fe146b63d5f7f673f3e5b77538a0e9088b99` |
| `solc` | `0.8.39+commit.ce47f2c8` | https://binaries.soliditylang.org/linux-amd64/solc-linux-amd64-v0.8.39+commit.ce47f2c8 | `b8b0642d46838575d3177628b685564b52f51f2aee546cb4dce781951d23c666` |
| `forge-std` (MIT OR Apache-2.0) | v1.18.0 (tag commit `429be6ed31a0`) | https://github.com/foundry-rs/forge-std/archive/refs/tags/v1.18.0.tar.gz | `b2a5b8d16e5b2885117025fd4b5b5c294c61fc0133080f8eb1095bb91867fadc` |

`forge-std` sources and licences are vendored under `lib/forge-std/`.
Run tests offline with:

```bash
FOUNDRY_OFFLINE=true forge test
```
