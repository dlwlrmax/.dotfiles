# PoE2 fast upgrade flow — 1 shopping pass, 1 final verify

Use this prompt when the user wants gear upgrades for a PoE2 character and cares
about speed. Goal: useful Top-K picks with fewer Trade2 searches and almost no
manual PoB2 cloning.

Replace `<...>` before running. Do not modify the build unless the user asks.

## Contract (do not exceed)

- **Baseline:** reuse captured stats/XML if the build slot and gear have not changed;
  otherwise run once: `poe2 pob stats --slot <build-slot> --full --json` +
  `poe2 pob audit --slot <build-slot> --json` and save the export.
- **Search:** at most **2 Trade2 invocations total** (1 initial + 1 tighten/retry max).
  One invocation handles all target slots via `--shopping-list`.
- **Reference check:** one lightweight poe.ninja lookup per upgrade request
  (Step 0.5). It does not count against the Trade2 invocation cap.
- **Candidate PoB verification:** **0 manual clone/equip per candidate**. Use the
  PoB2 evaluation built into `poe2 trade picks`. Run manual clone/equip **once**
  for the selected bundle only.
- **Final verification:** one clone + `poe2 pob stats --full --json` +
  `poe2 pob audit --json`; delete the clone afterwards.
- **Buying:** Instant Buyout only (`securable`; never add `--include-whisper` unless
  explicitly asked). Never whisper, buy, list, or edit the real build. Show Top 2–3
  curated picks with account-pinned `buy_url` + `fallback_search_url`; never dump
  raw listing arrays.
- Cache every JSON response in `/tmp/opencode/poe2-<goal>-<slot>.json`; never rerun
  an identical query.
- If realm is unset, ask international vs CN (`international` / `cn`) before search.

## Step 0 — one baseline read

If the saved baseline is missing, run only what is missing. Do **not** audit every
candidate. Read:

- current effective DPS/total DPS, EHP, ES, Evasion, Life, Mana/regen/cost;
- resistances + overcap + attributes + requirements + Spirit;
- item currently in each target slot.

If `trade picks` or `trade plan` can use the existing XML, pass its path directly
via `--from-build`. Do not export again if the file exists.

## Step 0.5 — poe.ninja reference builds

Before searching upgrades, check how similar builds are geared. This is a
reference for priorities, not a Trade2 search.

- Check `poe2 ninja snapshots` for current league freshness, then query the same
  league (default SC Trade), ascendancy and main skill with `poe2 ninja search`
  / `poe2_ninja_search`.
- If the local BuildStore has fewer than ~5 current league matches or the data is
  stale, open the filtered live poe.ninja builds page in the real browser. Import
  a build when detailed stats/gear are needed:
  `poe2 ninja character <URL> --json`.
- Pick 2–3 representative builds: current league, same ascendancy + main skill;
  include one tanky/balanced direction (EHP/ES) and one high-DPS direction when
  available; note CI vs Life/ES and budget tier.
- Extract common patterns — support gems, defenses, key gear slots/uniques,
  anoints, flasks — and compare with the player's build to choose target slots
  and weights. Treat them as soft references; never copy an out-of-budget unique
  or let a reference override the player's hard constraints from Step 1.
- Save any snapshot/search/import JSON as `/tmp/opencode/poe2-ref-*.json` and
  keep the 2–3 reference URLs. If live poe.ninja is unavailable, report that and
  continue the upgrade search without blocking.

## Step 1 — derive hard constraints before searching

For every target slot, calculate what the replacement must supply if the current
item is removed. Use the real uncapped values, not only the 75% display, and round
up to whole numbers.

- **Attribute:** `need >= max(0, requirement - (current_total - current_item_value))`.
- **Elemental resistance:** use uncapped current = `75 + overcap` (or missing value);
  subtract current item's contribution; `hard_min = max(0, 75 - remaining)`.
  If affordable, set an overcap target (`+25` desired; configurable) as a second
  floor (`target = max(0, 100 - remaining)`), but do not make the hard cap depend
  on it.
- **Chaos resistance / other caps:** same rule.
- **Spirit:** if removing the item loses Spirit, set the new item's minimum Spirit
  to cover the lost amount; reject bundles with Spirit below what the active skills need.
- **Level:** cap with `--max-req-level <character level>`; do not show unusable items.
- **Damage preservation:** set a max acceptable DPS loss (default **2%**, or
  `0%` for near-zero-loss mode). For DPS priority use `FullDPS`; for pure defense
  use `TotalEHP`; for mixed EV/ES + DPS use `balanced`/`TotalEHP` and check DPS delta.
  For EV/ES goals add explicit `--min-ev` / `--min-es` floors.
- **Base/category:** use exact slot/category; jewels and rings need explicit slot
  names (`Jewel <nodeId>`, `Ring 1`, `Ring 2`). Keep explicit mods additive across
  slots; do not assume a stat on one item can cover another slot unless verified.

## Step 1.5 — rank mod impact before searching

Run one local PoB2 stat-weight computation per target slot before writing the
shopping list. This ranks which tradeable mods actually move the chosen objective;
it is local math, not a Trade2 search.

```bash
poe2 pob weights \
  --slot <build-slot> \
  --equip-slot <slot> \
  --objective <balanced|dps|ehp> \
  --json \
  > /tmp/opencode/poe2-weights-<slot>.json
```

- Read `weights[]`; sort by `weight` descending (also inspect `dps_per_unit` /
  `ehp_per_unit` and `roll_min`/`roll_max`). Keep the top 2–3 legal, tradeable
  stats for that slot. Use `dps` for DPS goals, `ehp` for defense, `balanced` for
  mixed/EV+ES goals.
- Priority order for every search:
  1. **Hard survival/requirements** from Step 1 (attrs, 75% caps, Spirit,
     req-level, DPS-loss cap).
  2. **Highest-impact mods** from the weight ranking: add 1–2 as explicit `stats`
     floors when they are must-have, or as soft `--weight` preferences when using
     direct CLI flags. Use the exact stat label/ID shown in the weights JSON.
  3. **Roll quality / price** (value), then rarity/luxury stats.
- Never lower a hard constraint to chase a high weight. Do not rerun weights
  during search retries or per candidate.
- If a top weight is not applicable to the slot/base/tag, drop it and use the next
  valid weight; do not loop.

## Step 2 — one combined shopping-list search

Write `/tmp/opencode/poe2-shop.json` (one entry per target slot; max 2–3 slots per
pass to keep the result reviewable):

```json
[
  {
    "slot": "Helmet",
    "category": "helmet",
    "max_price": "3.8d",
    "stats": [
      "intelligence >= 17",
      "cold resistance >= 9",
      "lightning resistance >= 30"
    ],
    "min_es": 430,
    "pob_objective": "TotalEHP",
    "top_k": 3
  },
  {
    "slot": "Jewel 36130",
    "category": "jewel",
    "max_price": "2d",
    "stats": [
      "explicit.stat_2106365538 >= 14",
      "explicit.stat_4188894176 >= 10",
      "explicit.stat_681332047 >= 3"
    ],
    "pob_objective": "FullDPS",
    "top_k": 3
  }
]
```

Run one command:

```bash
poe2 trade picks \
  --from-build <path-or-slot-xml> \
  --shopping-list /tmp/opencode/poe2-shop.json \
  --joint-cart \
  --top-k 3 \
  --json \
  > /tmp/opencode/poe2-shop-result.json
```

- `--joint-cart` checks all selected slots together in a scratch PoB2 slot for
  75/75/75 resistances, attributes and Spirit; read `joint_cart.status`
  (`feasible`, `infeasible`, `not_found`, `no_distinct_cart`, `unmeasured`).
- Use explicit `slot` names for rings/jewels; otherwise they may be skipped.
- `--verify-pins` is optional and only for the chosen finalists near buying time;
  it adds extra Trade2 requests.
- No `--curate` flag on `trade picks` (it is invalid there). `--curate` belongs to
  `trade upgrades`.

### Sample-size gate (avoid cheap-junk sampling)

- Target roughly **10–50 market matches per slot** after hard filters.
- If a slot has hundreds+ matches and picks look like 20 cheapest junk, add one
  primary roll floor (e.g. `min_es`, EV%, attack speed) in the **same retry**;
  do not run per-candidate queries.
- If 0 matches, relax exactly **one** optional constraint (prefer overcap target,
  then a luxury stat, then rarity/quality) and retry once. If still 0, report
  no-valid-listing instead of looping.
- Keep Top-K = 3. Do not request >3 per slot.

## Step 3 — select and verify exactly one bundle

1. Read only `top_picks`/`joint_cart` from the saved JSON; shortlist 2–3 offers per
   slot that satisfy hard requirements and the DPS-loss cap.
2. Prefer value picks; do not choose a listing solely because it is cheapest.
3. Clone **once** the selected bundle into a scratch slot:

   ```bash
   poe2 pob slots --clone-from <base-slot> --clone-to verify_<goal> --json
   poe2 pob equip --slot verify_<goal> --equip-slot "<slot>" --file <item.txt> --json
   poe2 pob stats --slot verify_<goal> --full --json > /tmp/opencode/poe2-<goal>-stats.json
   poe2 pob audit --slot verify_<goal> --json > /tmp/opencode/poe2-<goal>-audit.json
   poe2 pob slots --delete verify_<goal> --json
   ```

4. Compare baseline → new: requirements/attributes, all resistances (+chaos), Spirit,
   Mana sustainability, DPS, EHP, ES, Evasion, Life. Must pass hard caps and DPS
   loss limit. If the joint-cart was infeasible, stop and report; do not start
   another wide search.

## Step 4 — report

Compact report only:

- Changed slots + item name/base/price/seller, key mods (including rune/socket
  contribution if present), count of visible sockets/augments.
- Exact deltas: DPS (%), EHP (%), ES, Evasion, Life, resistances, attributes, Mana,
  Spirit, requirement check.
- Account-pinned `buy_url` + `fallback_search_url` for each Top pick; advise
  verifying the live listing before buying.
- poe.ninja reference: 2–3 build URLs and the common pattern compared with the
  player's build, including how it shaped upgrade priorities.
- Alternatives only if useful (1–2 rejected options), and one note that no purchase
  or whisper was performed.

## Quick decision rules

- If only one slot is requested, skip `--shopping-list` and run one direct
  `poe2 trade picks --from-build ... --slot ... --stat ... --pob-objective ... --top-k 3 --json`.
- If the user has a total budget across slots, pass per-entry `max_price` values
  that sum to the cap, or use `poe2 trade plan --offers <shortlist.json>` once
  after shortlisting.
- If the user changes priority (DPS/EHP/balanced) or asks for a different res
  overcap target (default here `+25`), rerun only the relevant `pob weights` and
  one search; do not redo the whole flow.
- If no result passes after the retry, say which constraint caused the empty
  set and ask one focused question; do not run exploratory passes.
