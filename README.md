# RWAAssetToken

Compliance-gated **ERC-1155 tokenization of real-world assets** (real estate, art, luxury goods).
Each token `id` is one asset; a holder's balance is their **fractional ownership** of it.

What makes it RWA rather than a plain multi-token is the **compliance gate**: only allowlisted
(KYC-verified) addresses may hold or transfer fractions. The check lives in `_update`, so it
covers mint, transfer and batch paths uniformly — including revocation (a sanctioned holder can
no longer move their fractions).

Supply per asset is **finalized at issue**: re-issuing an existing `id` reverts, so existing
fractional holders can never be diluted. Compliance recovery for a revoked holder
(`forceTransfer`/`redeem` by the COMPLIANCE role) is the documented next step — deliberately
out of scope for this showcase.

## Design

| Concern | Approach |
|---|---|
| Asset model | ERC-1155 — `id` = asset, balance = fractional share |
| Compliance | `allowed[]` allowlist enforced in `_update` (mint/transfer/batch) |
| Roles | `DEFAULT_ADMIN` (upgrade/pause), `ISSUER` (mint), `COMPLIANCE` (allowlist) — separated |
| Metadata | per-asset deed URI via `ERC1155URIStorage` |
| Supply | `ERC1155Supply` — `totalSupply(id)` tracked for the invariant |
| Upgradeability | UUPS (ERC1967 proxy), `_authorizeUpgrade` admin-gated, storage `__gap` |
| Safety | `Pausable`, `Ownable`-style role checks, `_disableInitializers` in constructor |

## Tests

```
forge test
```

- 12 unit tests: issue/supply/URI, re-issue guard (no dilution), allowlist gate (to-unverified,
  from-revoked, batch to-unverified), batch transfer, pause, role separation
  (issuer/compliance/admin), upgrade authorization.
- Invariants (`fail_on_revert = true` — a silently reverting handler cannot pass green):
  - `supplyEqualsSumOfBalances` — for every asset, `totalSupply(id)` always equals the sum of
    on-chain balances (no mint drift, no leak).
  - `outsiderHoldsNothing` — with mid-run KYC revocations and attempted transfers to a
    never-allowlisted outsider, no fraction ever leaks outside the allowlist.

## Deploy

```
PRIVATE_KEY=0x... ADMIN=0x... forge script script/Deploy.s.sol --rpc-url <url> --broadcast
```

Deploys the implementation behind an ERC1967 UUPS proxy and initializes the admin/issuer/compliance roles.

---
Author: **Fenix Return** — Solidity / smart-contract engineer. More: https://github.com/Fexixreturn
