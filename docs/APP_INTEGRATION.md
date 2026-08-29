# App integration contract

## Robinhood Chain mainnet deployment

Chain ID: `4663`

| Contract | Address |
| --- | --- |
| `CadraAssetRegistry` | `0xbc1c27306C487c68B9F8865aBF9fa9Ae7575fb93` |
| `CadraDepthTreasury` | `0x63f444ADfF152a106ED245c50733e518c5FFFEb8` |
| `CadraRewardsDistributor` | `0x985dFF627Cc7C0323EB5C61e8C7De42B1630451f` |
| `CadraFeeRouter` | `0x9837e65B28f7dd8993dA641FD786CEcC0cA1471a` |
| `CadraSetFactory` | `0x4ec6C08c96332FcF0dF490c7951B0b1416594dC8` |
| `CadraSplitFactory` | `0xBA4582fF69991A2dE149b3c0592F07F8d4E74bCE` |
| `CadraProtocolLens` | `0x332e4eACF4369ae9E42F2411dB7d02564789419d` |

All seven contracts were verified as exact compiler matches on Robinhood Chain Blockscout on 2026-08-29. The app must
still verify chain ID and runtime bytecode before enabling wallet writes. Core deployment does not imply that any asset,
Cadra Set, or Cadra Split is approved or active.

The first canonical Set was activated after core deployment:

| Product | Address | Activation transaction |
| --- | --- | --- |
| `Cadra Equity 15 (cEQ15)` | `0x73D032Fb01b5176a3BABD4cBFCC2E5491fA7B653` | `0xbd106b12a91628058226f6a7dd3d18e94db517924ff63ff9b26c8e0cdd77817f` |

The future React app should treat factories as canonical discovery sources and `CadraProtocolLens` as an optional batched
read surface. It must never accept a Set or Split address only because a URL or wallet supplies it; verify
`setFactory.isSet(address)` or `splitFactory.isSplit(address)`.

## Read flow

1. Load deployment addresses from a chain-ID-keyed, checksummed configuration file.
2. Require wallet chain `4663` before enabling writes.
3. Page factory lists; use conservative Lens limits (for example 25).
4. Read Set components/reserve state or Split collateral/tranche/reserve/settlement state directly for transaction review.
5. Show fee BPS, maturity, oracle, paused state, and minimum outputs before signing.

## Write flow

- Set mint: call `previewMint`, approve each exact or bounded component input, then `mint(shares, receiver, maxInputs)`.
- Set redeem: call `previewRedeem`, show every component output, then `redeem(shares, receiver, minOutputs)`.
- Split deposit: call `previewDeposit`, approve total collateral input, then submit slippage bounds.
- Split recombine: call `previewRecombine`, verify both tranche balances, then submit max senior burn/min collateral output.
- Split settlement: backend retrieves the signed Data Streams report for the exact maturity; anyone may submit it.
- Split redemption: redeem senior and junior independently after settlement with minimum collateral outputs.
- Rewards: backend generates the standard double-hashed Merkle leaf and returns proof; app verifies locally before claim.

Every transaction UI must simulate with `eth_call`, estimate gas, decode custom errors, wait for a receipt, and refresh
state from logs plus direct reads. “Unlimited approval” should not be the default. Contract ABI artifacts are produced in
`out/<Source>.sol/<Contract>.json`; the app build should copy only the `abi` field for the canonical contracts and pin it to
the reviewed deployment commit.

## Required indexing

Index `SetCreated`, `SplitCreated`, mint/redeem/recombine/settle events, fee distributions, campaign creation/claims, and
pause/asset events. The indexer is a performance layer only; reserve and entitlement claims displayed as final must be
confirmed from onchain state.
