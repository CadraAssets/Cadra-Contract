# Cadra core — Robinhood Chain mainnet deployment

Deployment date: 2026-08-29
Chain ID: `4663`
Deployer: `0xC6c2c79414F86CA1f7055dE6f5DB297d362aB5BE`
Result: **SUCCESS**

## Compiler and build

- Solidity: `0.8.30+commit.73712a01`
- Compiler SHA-256: `ccbd3ed44d5fbd26fe039702d403421f1212d2e8752e3cbe3bfd074986911586`
- EVM version: `cancun`
- Optimizer: enabled, `10000` runs
- via-IR: enabled
- Broadcast mode: sequential (`--slow`)
- Source-verification input: [`blockscout-standard-input.json`](./blockscout-standard-input.json)
- Foundry broadcast artifact: `broadcast/DeployCadra.s.sol/4663/run-latest.json`

## Contracts and transactions

| Contract | Address | Deployment transaction | Blockscout source |
| --- | --- | --- | --- |
| `CadraAssetRegistry` | `0xbc1c27306C487c68B9F8865aBF9fa9Ae7575fb93` | [`0xff541f...3154`](https://robinhoodchain.blockscout.com/tx/0xff541f9205b0a3111562ffd2dca7a1aaf983809d4c0bf31ddea23ee74a2e3154) | [Exact match](https://robinhoodchain.blockscout.com/address/0xbc1c27306C487c68B9F8865aBF9fa9Ae7575fb93?tab=contract) |
| `CadraDepthTreasury` | `0x63f444ADfF152a106ED245c50733e518c5FFFEb8` | [`0x473381...7dab`](https://robinhoodchain.blockscout.com/tx/0x4733818d0330339fde557f249c5db13646a9f9f3d7cf3bef9089fa28f6ed7dab) | [Exact match](https://robinhoodchain.blockscout.com/address/0x63f444ADfF152a106ED245c50733e518c5FFFEb8?tab=contract) |
| `CadraRewardsDistributor` | `0x985dFF627Cc7C0323EB5C61e8C7De42B1630451f` | [`0x57f74e...21e1`](https://robinhoodchain.blockscout.com/tx/0x57f74e67a4f2a91d8b509eb8a1cfc06894bbf3389f7e8dcbbbd7d8e90feb21e1) | [Exact match](https://robinhoodchain.blockscout.com/address/0x985dFF627Cc7C0323EB5C61e8C7De42B1630451f?tab=contract) |
| `CadraFeeRouter` | `0x9837e65B28f7dd8993dA641FD786CEcC0cA1471a` | [`0x20f5ad...9414`](https://robinhoodchain.blockscout.com/tx/0x20f5adb72b9a3e97aa8e5b39b3c47844e577d0135cd202d8d06e4f962ceb9414) | [Exact match](https://robinhoodchain.blockscout.com/address/0x9837e65B28f7dd8993dA641FD786CEcC0cA1471a?tab=contract) |
| `CadraSetFactory` | `0x4ec6C08c96332FcF0dF490c7951B0b1416594dC8` | [`0xa031c4...e8ed`](https://robinhoodchain.blockscout.com/tx/0xa031c44ea5de08749042436070d26dd0098fb516c770b5d23760fe60e5b0e8ed) | [Exact match](https://robinhoodchain.blockscout.com/address/0x4ec6C08c96332FcF0dF490c7951B0b1416594dC8?tab=contract) |
| `CadraSplitFactory` | `0xBA4582fF69991A2dE149b3c0592F07F8d4E74bCE` | [`0x77dd13...4fcf`](https://robinhoodchain.blockscout.com/tx/0x77dd13627699bfdd70714d9b61394448ca20a6531535e6656eb7c4e87e324fcf) | [Exact match](https://robinhoodchain.blockscout.com/address/0xBA4582fF69991A2dE149b3c0592F07F8d4E74bCE?tab=contract) |
| `CadraProtocolLens` | `0x332e4eACF4369ae9E42F2411dB7d02564789419d` | [`0x463760...af4b`](https://robinhoodchain.blockscout.com/tx/0x463760ca856892bcf09c28ad3db7c048b3623b5229fa8eda08d829d7c40aaf4b) | [Exact match](https://robinhoodchain.blockscout.com/address/0x332e4eACF4369ae9E42F2411dB7d02564789419d?tab=contract) |

All seven receipts returned status `1`.

## Post-deployment assertions

- Runtime code present at all seven addresses with the expected compiled sizes.
- Deployer nonce advanced from `0` to `7`.
- Deployer ending balance: `0.002666854300372 ETH`.
- Default admin: `0x51a0d07C4fD399EadD24959ee1f223203288685f` on all governed core contracts.
- Default-admin transfer delay: `172800` seconds.
- Guardian, listing, market-creator, depth-executor, and rewards-manager Safe roles match the approved addresses.
- Fee route: protocol treasury 50%, Cadra Depth 30%, Cadra Rewards 20%.
- Registry, fee-router, factory, Split implementation, rewards, and Lens wiring assertions passed.
- Initial Set count, Split count, and campaign count are zero; pausable contracts are unpaused.
- No assets were registered and no Set/Split market was created during deployment.

## Residual-risk waiver and activation boundary

Before broadcast, the operator explicitly accepted the documented absence of independent audits and testnet rehearsal,
unfinalized RWA/oracle and governance runbooks, missing independent bytecode reproduction, non-upgradeability, and bounded
gas margin. That waiver applied only to deploying the core contracts.

Asset registration, adapter authorization, reward campaigns, Cadra Set creation, and Cadra Split creation remain separate
Safe-governed actions and require reviewed parameters. Deployment success is not approval to activate a market.

## Post-deployment market activation

### Cadra Equity 15 (`cEQ15`)

- Activation transaction: [`0xbd106b...7817f`](https://robinhoodchain.blockscout.com/tx/0xbd106b12a91628058226f6a7dd3d18e94db517924ff63ff9b26c8e0cdd77817f)
- Canonical Set: [`0x73D032Fb01b5176a3BABD4cBFCC2E5491fA7B653`](https://robinhoodchain.blockscout.com/address/0x73D032Fb01b5176a3BABD4cBFCC2E5491fA7B653)
- Market Creator Safe: `0x0C31EdfB2D904A32F83F18Db7517895094aa5b87`
- Factory canonical status: `true`
- Components: `15`
- Unit per component: `0.01` token (`10000000000000000` base units at 18 decimals)
- Issuance fee: `25` bps
- Redemption fee: `25` bps
- Initial state: unpaused, total supply `0`
