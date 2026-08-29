# Deployment runbook

## Mandatory mainnet gates

Mainnet broadcast is prohibited until every item has a signed artifact:

1. Cadra Split economic specification and user disclosures approved by protocol, risk, and legal owners.
2. Two independent smart-contract security reviews completed; all critical/high findings closed and fixes retested.
3. Exact Robinhood token addresses reviewed for implementation, decimals, transfer behavior, admin controls, and liquidity.
4. Exact Chainlink Data Streams feed ID, report version, decimals, subscription, and maturity-report retrieval verified.
5. Governance Safe addresses, signer policies, timelock delay, guardian separation, and operational runbooks approved.
6. Full deployment plus create/mint/recombine/settle/redeem rehearsal passed on Robinhood Chain testnet.
7. Heavy CI, lint, bytecode limits, Slither review, and mainnet-fork dry-run green at the deployment commit.
8. Deployment bytecode and constructor arguments independently reproduced and reviewed by a second operator.
9. Deployer funded only with bounded gas, hardware-backed key loaded outside source control, nonce confirmed.
10. Explicit final broadcast approval issued for the reviewed commit, addresses, and calldata.

## Simulation

Copy `.env.example` to a local ignored file and use a reliable authenticated RPC. First run the production deployment
script without `--broadcast`; it will build transactions and verify wiring but persist nothing:

```powershell
forge script script/DeployCadra.s.sol --target-contract DeployCadra --rpc-url $env:RH_RPC_URL -vvvv
```

The script refuses any chain other than `4663` and requires distinct admin, guardian, and treasury addresses.

## Broadcast and verification

Only after all gates are signed:

```powershell
forge script script/DeployCadra.s.sol --target-contract DeployCadra --rpc-url $env:RH_RPC_URL `
  --sender $env:DEPLOYER_ADDRESS --ledger --broadcast --slow -vvvv
```

The address provided through `DEPLOYER_ADDRESS` must match the connected hardware signer. The script never reads a raw
private key. Then verify each address against Robinhood Blockscout using chain ID `4663`, record compiler settings and constructor
arguments, transfer any remaining deployer funds, and execute post-deploy role/wiring assertions from an independent RPC.

Do not list assets or create markets in the deployment transaction. Those actions require separate reviewed proposals
containing the asset risk memo and oracle configuration.

## Rollback posture

Contracts are non-upgradeable. A bad deployment is abandoned before listing assets. After activation, guardian actions
can block new mint/deposit risk, but existing redemption and settlement remain available. There is no hidden admin path to
rewrite composition, maturity, waterfall, or balances.
