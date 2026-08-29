# Cadra Protocol Contracts

Production Solidity implementation of the five Cadra product layers. The canonical deployment is live on Robinhood
Chain mainnet (chain ID `4663`).

## Protocol modules

| Concept layer | Implementation |
| --- | --- |
| Cadra Sets | `CadraSetFactory`, immutable-composition `CadraSet` ERC-20 positions |
| Cadra Split | `CadraSplitFactory`, clone-based `CadraSplitVault`, portable senior/junior ERC-20 claims |
| Cadra Depth | `CadraDepthTreasury`, governance-approved assets and atomic adapter approvals |
| Cadra Positions | Set and tranche ERC-20s plus `CadraProtocolLens` app aggregation |
| Cadra Rewards | `CadraRewardsDistributor`, funded Merkle campaigns from realized fee assets |

Shared services are `CadraAssetRegistry`, `CadraFeeRouter`, and the settlement-oracle adapters under `src/oracles`.

## Toolchain

- Foundry 1.7.1
- Solidity 0.8.30, Cancun EVM, optimizer 10,000 runs, `via_ir`
- OpenZeppelin Contracts 5.6.1
- forge-std 1.16.1
- Slither 0.11.5 in the ignored `.venv-security` environment

## Verification

```powershell
forge fmt --check
forge lint
forge build --sizes
forge test -vv
$env:FOUNDRY_PROFILE='ci'; forge test -vv
slither . --compile-force-framework foundry --filter-paths "lib|test|script" --exclude-dependencies
```

The heavy CI profile executes 10,000 cases per fuzz test and 100,000 invariant handler calls. Coverage instrumentation
is currently blocked by a Solidity/Foundry source-map stack limitation when the required `via_ir` pipeline is disabled;
this is documented rather than hidden.

## Robinhood Chain dry-run

Use a production RPC provider when available:

```powershell
forge script script/DryRunRobinhood.s.sol --target-contract DryRunRobinhood --fork-url $env:RH_RPC_URL -vv
```

Do not add `--broadcast`. The script rejects any chain other than `4663`, uses no key, deploys only temporary mock assets
inside the local fork, and asserts Set backing plus complete Split settlement/redemption.

The public Robinhood RPC presented an expired TLS certificate to Forge on 2026-08-29. `tools/local_rpc_relay.py` exists
only to reproduce a keyless, read-only local fork through localhost. It disables upstream certificate validation and must
never carry credentials or broadcast traffic.

## Mainnet status

The seven core contracts were deployed and exact-match verified on 2026-08-29. Canonical addresses, transaction hashes,
compiler settings, governance roles, bytecode evidence, and residual-risk boundaries are recorded in
[`deployments/robinhood-mainnet-2026-08-29.md`](deployments/robinhood-mainnet-2026-08-29.md).

Post-deployment activation:

- 15 canonical RWA assets registered for Cadra Sets
- `Cadra Equity 15 (cEQ15)` created at `0x73D032Fb01b5176a3BABD4cBFCC2E5491fA7B653`
- Split count: `0`
- reward campaign count: `0`

Core deployment and market activation were explicitly accepted without an independent audit or testnet rehearsal. That
waiver does not remove the need for reviewed oracle, collateral, campaign, and operational policies before activating
additional protocol surfaces. The contracts are non-upgradeable; use the deployment and security documents before any
governance transaction.

## Repository safety

- `.env`, build output, broadcast artifacts, caches, and local security environments are ignored.
- `.env.example` contains public configuration only.
- Dependencies are pinned as Git submodules.
- Never commit deployer keys, Safe owner keys, unrestricted RPC credentials, Chainlink credentials, or Merkle source data.
