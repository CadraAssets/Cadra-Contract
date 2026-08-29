# Robinhood Chain mainnet readiness

Assessment date: 2026-08-29
Target chain: Robinhood Chain mainnet (`4663`)
Status at core deployment: **DEPLOYED — CORE ONLY**

Historical note: the core-only gate described below was subsequently followed by Safe-governed registration of 15 RWA
assets and activation of `Cadra Equity 15 (cEQ15)`. See `robinhood-mainnet-2026-08-29.md` for the current canonical state.

## Current deployment signer candidate

- Address: `0xC6c2c79414F86CA1f7055dE6f5DB297d362aB5BE`
- Onchain type: EOA (empty runtime code)
- Nonce after deployment: `7`
- Balance after deployment: `2,666,854,300,372,000 wei` (`0.002666854300372 ETH`)
- Local signer: encrypted Foundry keystore named `cadra-deployer`; the operator confirmed its password-backed address is
  `0xC6c2c79414F86CA1f7055dE6f5DB297d362aB5BE`
- Latest funding check: `0.001720952934672 ETH` estimated at `0.069148 gwei`, or
  `0.0022372388150736 ETH` with a 30% safety margin
- Status: one-time core deployment completed; signer must not receive protocol roles
- Permitted purpose: no further protocol transactions unless separately approved
- Not approved as: production admin, guardian, or protocol treasury

No private key is stored in the current configuration. `DeployCadra.s.sol` must use the encrypted external Foundry signer.
Never place a private key, keystore password, or seed phrase in this file, source control, environment configuration, or
chat. The prior plaintext-key deployer remains retired.

## Verified critical-role Safe accounts

The three role contracts below were read directly from Robinhood Chain mainnet on 2026-08-29. Each is a deployed Safe
v1.4.1 proxy with the expected seven owners and an unused Safe nonce of `0`.

| Role | Safe proxy | Owners | Threshold | Onchain state |
| --- | --- | ---: | ---: | --- |
| `ADMIN` | `0x51a0d07C4fD399EadD24959ee1f223203288685f` | 7 | 5/7 | Verified |
| `GUARDIAN` | `0x5f4667c31Cc6Cf43b32Cb2e32Df640015ABf6aE3` | 7 | 4/7 | Verified |
| `PROTOCOL_TREASURY` | `0xE6110e3153222b489FB802a93ABF15B7523C46D8` | 7 | 5/7 | Verified |

The three Safe proxy addresses are distinct and therefore satisfy the contract-level address separation requirement. All
three currently use the same owner set, so compromise and availability remain correlated across governance, emergency,
and treasury control. This correlation must be explicitly accepted in the signer policy or reduced before final approval.

## Verified operational-role Safe accounts

The four operational role contracts were also read directly from Robinhood Chain mainnet on 2026-08-29. Each is a
deployed Safe v1.4.1 proxy with the same expected seven owners and an unused Safe nonce of `0`.

| Role | Safe proxy | Owners | Threshold | Onchain state |
| --- | --- | ---: | ---: | --- |
| `LISTING_MANAGER` | `0x58B4C49216CEe1F92e10746ee1b733FDaDf5CEA7` | 7 | 5/7 | Verified |
| `MARKET_CREATOR` | `0x0C31EdfB2D904A32F83F18Db7517895094aa5b87` | 7 | 5/7 | Verified |
| `DEPTH_EXECUTOR` | `0xCCFD9954FfdFc66BBc47b6149b2DA24a010c5b74` | 7 | 4/7 | Verified |
| `REWARDS_MANAGER` | `0x6ebb512a6d1Ee66D52b33e99B09f9cF4f9B12487` | 7 | 4/7 | Verified |

## Verified Safe owners

The seven supplied addresses were checked against Robinhood Chain mainnet on 2026-08-29. Each address currently has
empty runtime code, nonce `0`, and balance `0`; therefore each is an EOA, not a deployed Safe or timelock.

| Owner | Supplied EOA | Safe membership |
| --- | --- | --- |
| Owner 1 | `0xBed724d92935b0444a870C1DEA03a570045DCD9d` | Admin, Guardian, Treasury |
| Owner 2 | `0x8B74DB114C0e585489f580368DC70d8156eFfc08` | Admin, Guardian, Treasury |
| Owner 3 | `0x4215A5D1a47a7b4a02a64A5281Ec9b7E8f3704Af` | Admin, Guardian, Treasury |
| Owner 4 | `0x14361D7ca4066C4937a38A45D89263B6e2dE5C56` | Admin, Guardian, Treasury |
| Owner 5 | `0xb2275d30816305ec2e5d0d97b4A3267BA9E2F77F` | Admin, Guardian, Treasury |
| Owner 6 | `0xe8c785097369E27f15da1fa351b9E0bE958E31a0` | Admin, Guardian, Treasury |
| Owner 7 | `0x15Dbc198432F7a2699CF617134DE551278C9a9e5` | Admin, Guardian, Treasury |

The owner EOAs must never be assigned directly to Cadra protocol roles. Signer custody, backup, key rotation, loss,
incident response, and Safe transaction coordination still require a written and rehearsed runbook.

## Recommended initial asset candidates

These are candidates only. The core deployment does not list assets or create markets.

### Settlement and liquidity assets

| Purpose | Symbol | Canonical mainnet address | Decimals | Review state |
| --- | --- | --- | ---: | --- |
| Cadra Split collateral / Set component | WETH | `0x0Bd7D308f8E1639FAb988df18A8011f41EAcAD73` | 18 | Canonical metadata/code confirmed; full asset risk memo missing |
| Set component / fee asset | USDG | `0x5fc5360D0400a0Fd4f2af552ADD042D716F1d168` | 6 | Canonical metadata/code confirmed; full asset risk memo missing |

WETH and USDG are infrastructure assets. They are not a substitute for Cadra's RWA products.

### RWA product candidates

The following contracts were resolved from Robinhood's live Stock Token registry/API on 2026-08-29. They are proposed
components for product and integration work, not approved listings.

| RWA class | Symbol | Canonical mainnet address | Decimals | Registry state | Remaining review |
| --- | --- | --- | ---: | --- | --- |
| Tokenized equity | AAPL | `0xaF3D76f1834A1d425780943C99Ea8A608f8a93f9` | 18 | Active | Multiplier/corporate-action, oracle, liquidity, concentration, and legal review |
| Tokenized equity ETF | SPY | `0x117cc2133c37B721F49dE2A7a74833232B3B4C0C` | 18 | Active | Oracle, liquidity, overlap, market-hours, and legal review |
| Tokenized equity ETF | QQQ | `0xD5f3879160bc7c32ebb4dC785F8a4F505888de68` | 18 | Active | Oracle, liquidity, overlap, market-hours, and legal review |
| Tokenized commodity ETF | GLD | `0xC9a981FEE1F9DEc688bb123ccDeCc63D0deBFC4e` | 18 | Active | Oracle, liquidity, commodity/ETF structure, market-hours, and legal review |

Recommended first product proposal: `Cadra RWA Core Set v1`, using only reviewed tokens from this RWA table. Exact
components, units/weights, creation fee, capacity, rebalance/migration policy, and emergency-exit disclosures remain
unsigned. A tokenized Treasury Set must not be advertised until exact active treasury-token contracts are separately
resolved and reviewed.

Stock Token addresses and status must be re-resolved from Robinhood's live registry immediately before any listing
proposal. The app and risk service must handle `uiMultiplier()`/`currentMultiplier`, pending multiplier changes, corporate
actions, trading halts, and inactive status. A matching symbol at another address is not canonical.

## Latest mainnet no-broadcast simulation

Assessment date: 2026-08-29
Approximate fork block: `49,014,378`
Result: **PASS — simulation only; no transactions broadcast**

- Solidity compiler: official `0.8.30+commit.73712a01` Windows binary
- Compiler SHA-256: `ccbd3ed44d5fbd26fe039702d403421f1212d2e8752e3cbe3bfd074986911586` (matched official manifest)
- Transactions simulated: `7`
- Estimated gas used: `24,887,964`
- Sampled gas price: `0.142432001 gwei`
- Estimated native balance required: `0.003544842513335964 ETH`, excluding safety margin
- Wiring assertions: passed

Predicted addresses below remain valid only while deployer nonce is `0` and deployment bytecode/order are unchanged.

| Contract | Predicted address |
| --- | --- |
| `CadraAssetRegistry` | `0xbc1c27306C487c68B9F8865aBF9fa9Ae7575fb93` |
| `CadraDepthTreasury` | `0x63f444ADfF152a106ED245c50733e518c5FFFEb8` |
| `CadraRewardsDistributor` | `0x985dFF627Cc7C0323EB5C61e8C7De42B1630451f` |
| `CadraFeeRouter` | `0x9837e65B28f7dd8993dA641FD786CEcC0cA1471a` |
| `CadraSetFactory` | `0x4ec6C08c96332FcF0dF490c7951B0b1416594dC8` |
| `CadraSplitFactory` | `0xBA4582fF69991A2dE149b3c0592F07F8d4E74bCE` |
| `CadraProtocolLens` | `0x332e4eACF4369ae9E42F2411dB7d02564789419d` |

## Mainnet deployment outcome

Deployment date: 2026-08-29
Result: **SUCCESS — 7/7 transactions confirmed and 7/7 contracts verified exact match on Blockscout**
Deployment record: [`robinhood-mainnet-2026-08-29.md`](./robinhood-mainnet-2026-08-29.md)

The operator explicitly accepted the documented audit, testnet, RWA/oracle, governance-runbook, independent-reproduction,
non-upgradeability, and gas-margin risks before broadcast. This waiver authorized core deployment only. It does not approve
asset registration, adapter authorization, rewards campaigns, Cadra Set creation, or Cadra Split creation.

## Robinhood testnet preflight

Assessment date: 2026-08-29
Target chain: Robinhood Chain testnet (`46630`)
Result: **BLOCKED — rehearsal prerequisites missing**

- Deployer testnet balance: `0 ETH`
- Deployer testnet nonce: `0`
- Runtime code at each of the seven mainnet Safe addresses on testnet: empty
- Consequence: the mainnet Safe addresses cannot be reused as role contracts for a testnet rehearsal
- Required next step: create distinct testnet Safe proxies with the intended thresholds, fund the encrypted deployer with
  testnet ETH, deploy on testnet, and execute the full create/mint/recombine/settle/redeem plus governance/emergency flow

## Recommended fee configuration

- Admin transfer delay: `172800` seconds (2 days)
- Protocol treasury share: `5000` bps (50%)
- Cadra Depth share: `3000` bps (30%)
- Cadra Rewards share: `2000` bps (20%)
- Total: `10000` bps

These values are technically valid but still require economic-owner sign-off.

## Required role addresses

| Role | Required control | Status |
| --- | --- | --- |
| `ADMIN` | Safe multisig or TimelockController | Safe v1.4.1 verified at `0x51a0...685f`; timelock/signing policy pending |
| `GUARDIAN` | Independent Safe multisig | Safe v1.4.1 verified at `0x5f46...6aE3`; owner independence policy pending |
| `PROTOCOL_TREASURY` | Separate Safe multisig | Safe v1.4.1 verified at `0xE611...46D8`; treasury policy pending |
| `LISTING_MANAGER` | Risk committee Safe | Safe v1.4.1 verified at `0x58B4...CEA7`; listing policy pending |
| `MARKET_CREATOR` | Product/governance Safe | Safe v1.4.1 verified at `0x0C31...5b87`; product policy pending |
| `DEPTH_EXECUTOR` | Constrained operations Safe/automation | Safe v1.4.1 verified at `0xCCFD...5b74`; adapter/operations policy pending |
| `REWARDS_MANAGER` | Rewards operations Safe | Safe v1.4.1 verified at `0x6ebb...2487`; campaign policy pending |

`ADMIN`, `GUARDIAN`, and `PROTOCOL_TREASURY` are now distinct multisig contract accounts. Their identical owner set does
not provide organizational independence; thresholds alone do not remove this correlation.

## Mandatory gate matrix

| # | Gate | Evidence | Status |
| ---: | --- | --- | --- |
| 1 | Split economics, disclosures, risk/legal approval | No signed artifact | BLOCKED |
| 2 | Two independent smart-contract reviews | Internal Foundry/Slither only | BLOCKED |
| 3 | Exact token risk review | WETH/USDG plus four live RWA candidates identified; risk/oracle/corporate-action approvals missing | BLOCKED |
| 4 | Data Streams feed ID/version/decimals/subscription/backend | Verifier proxy only; feed configuration missing | BLOCKED |
| 5 | Safe roles, signer policy, timelock, incident runbook | All seven role Safes verified; timelock decision, custody attestations, and runbooks missing | BLOCKED |
| 6 | Full Robinhood testnet rehearsal | Deployer has 0 testnet ETH; the seven mainnet Safe addresses have no testnet bytecode; no rehearsal receipts | BLOCKED |
| 7 | Heavy CI/lint/size/Slither/mainnet-fork dry-run | 22/22 tests; 20,000 fuzz cases; 100,000 invariant calls; size green; 0 unreviewed Slither findings; deployment simulation passed | PASS |
| 8 | Independent bytecode/calldata reproduction | No second-operator signature | BLOCKED |
| 9 | Encrypted deployer, bounded funding, nonce check | Password-backed address confirmed by operator; EOA nonce 0; `0.004 ETH` exceeds the `0.0022372388150736 ETH` estimate with 30% margin | PASS |
| 10 | Final approval for exact commit/addresses/calldata | Operator explicitly accepted all documented residual risks and ordered the seven-contract core broadcast | WAIVED / DEPLOYED |

## Next approved action

Integrate the verified read-only core addresses into the React app. Before any Safe proposal registers an asset or creates a
Set/Split market, finalize signer/custody/incident policies, RWA risk and economic approvals, exact product units, Chainlink
feed metadata, and independent security review. No asset or market is active immediately after this core deployment.
