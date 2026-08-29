# Architecture and economic rules

## Design posture

Cadra v1 is non-upgradeable and reserve-first. Factories are canonical registries; individual markets have immutable
composition, fee terms, collateral, maturity, and oracle configuration. Governance can stop new risk but cannot stop a
user from redeeming an existing Set or a settled Split.

## Cadra Sets

Each `1e18` Set shares requires the configured base-unit quantity of every component. Mint inputs round reserve amounts
up; redemption outputs round down. Every successful state transition rechecks:

`component balance >= ceil(total Set supply × component unit / 1e18)`

Components must be sorted, unique, registry-approved, have at most 18 decimals, and cannot be fee-on-transfer or rebasing
assets. Composition and units never change after deployment.

## Cadra Split

One collateral deposit creates two transferable claims:

- senior: fixed USD notional per whole collateral unit;
- junior: residual collateral exposure.

Before maturity, matched senior/junior claims can recombine into collateral. There are no price-triggered liquidations.
At maturity, a verified price allocates collateral to senior claims first, capped by actual collateral; junior receives
the residual. If collateral value is insufficient, senior holders share the available collateral and junior receives
zero. Therefore the senior claim is not guaranteed stable and Cadra must not market the system as “no loss” or “no
liquidations” without qualification.

Settlement accepts only an oracle observation at or after maturity and within the market's configured delay. The
Robinhood adapter verifies Chainlink Data Streams v3/v4 reports and requires that the report's validity interval contain
the exact maturity timestamp, preventing callers from selecting an arbitrary later price.

## Fees, Depth, and Rewards

All product fees are paid in the underlying asset to `CadraFeeRouter`. The active route splits complete token balances
between protocol treasury, Depth, and Rewards. Route changes have a minimum two-day delay.

Depth may call only governance-approved adapters. Token allowances are granted for one adapter call and reset to zero in
the same transaction. Rewards campaigns can allocate only assets already held, use immutable Merkle roots and deadlines,
and reserve balances so governance cannot withdraw user allocations.

## Roles

- default admin: Safe/timelock; route changes, permissions, recovery, unpause;
- guardian: independent emergency Safe; pause and asset disable only;
- listing manager: vetted asset configuration;
- market creator: approved immutable Set/Split creation;
- Depth executor: operational Safe or constrained automation;
- rewards manager: publishes reviewed Merkle campaigns.

Admin, guardian, and protocol treasury must be distinct. EOAs are not acceptable for production control roles.
