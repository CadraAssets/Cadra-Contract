# Security model and review record

## Safety properties

1. Set reserves never fall below the deterministic requirement for outstanding supply.
2. Split collateral is at least the un-settled junior backing or the sum of settled tranche allocations.
3. Emergency pauses block new exposure but not Set redemption or Split settlement/redemption.
4. Governance recovery can transfer only reserve excess.
5. Reward allocations never exceed already-received token balances.
6. Depth adapter token approvals are atomic and return to zero.
7. Protocol product fees are capped at 1% per action.

## Trust assumptions

- governance correctly lists standard, non-rebasing, non-fee-on-transfer ERC-20 assets;
- market creators use audited oracle adapters and verified feed metadata;
- Chainlink verifier and report availability remain operational through the settlement window;
- Safe/timelock signers and Depth adapters are independently secured;
- Robinhood Chain remains live enough for users to settle and redeem.

## Static analysis

Slither 0.11.5 was run against production sources. A persistent Depth allowance identified during review was removed and
replaced with approve-call-reset execution. State changes in Split factory creation and settlement were moved before
external calls, with transaction rollback preserving atomicity.

Remaining findings are reviewed design characteristics:

- arbitrary ETH send / low-level call: required for governance-approved Depth adapters and paused admin recovery;
- calls in loops: bounded to 16 Set components or used in read-only paginated Lens functions;
- timestamp comparisons: required by timelocks, deadlines, deposit close, and maturity rules with day-scale buffers;
- strict zero-balance equality in the permissionless fee router: not used for price, auth, or accounting decisions;
- settlement verifier call: guarded by `nonReentrant` and checks-effects-interactions ordering.

## Known limitations

- Internal testing and static analysis do not constitute an independent audit.
- `ChainlinkRoundOracle` is generic and must not be used on Robinhood Chain unless a supported AggregatorV3 feed, decimals,
  round behavior, and L2-specific assumptions are independently verified. `ChainlinkDataStreamsOracle` is the intended
  Robinhood adapter.
- Chainlink report feed IDs, schema version, decimals, subscription access, and report retrieval backend are deployment
  inputs, not hardcoded assumptions.
- Source coverage reporting is blocked by the instrumentation compiler's stack-depth failure; fuzz/invariant execution
  and branch-focused unit tests remain green, but audit must review unexercised error paths.

Report vulnerabilities privately to the security contact configured by the Cadra team before launch.
