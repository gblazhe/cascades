# OLTC Voltage Control Notes

This note documents on-load tap changer (OLTC) voltage-control changes for the
AC cascading-failure model.

## Current implementation status

The current update adds the inactive infrastructure needed before the actual
OLTC control algorithm is connected to the cascade loop:

- optional OLTC columns are added to the Cascades branch format in `MPTool.brch`
- missing branch columns are initialized to zero inside `MPTool`
- branch columns after the MATPOWER branch output columns are preserved around
  `runpf`, `rundcpf`, `runopf`, and `rundcopf`
- AC/DC branch splitting preserves the full Cascades branch format instead of
  truncating AC branches at the `TYPE` column
- OLTC options are added to the main config files with `cp.oltc.enable = 0`
- typical OLTC engineering defaults are stored in `typicalValues.oltcValues()`

With `cp.oltc.enable = 0`, these changes should not move transformer taps or
change the modeled voltage-control behavior.

## Branch columns

The OLTC fields are stored directly in `mpc.branch` after the existing Cascades
AC/DC branch columns. This keeps transformer metadata attached to the branch row
when islands are extracted or AC/DC branches are split and joined.

| Column | Field | Meaning |
| --- | --- | --- |
| 41 | `OLTC_ENABLED` | 1 if OLTC control is active for the branch |
| 42 | `OLTC_REG_BUS` | regulated bus number |
| 43 | `OLTC_V_SET` | regulated voltage setpoint in p.u. |
| 44 | `OLTC_DEADBAND` | voltage deadband in p.u. |
| 45 | `OLTC_TAP_STEP` | discrete tap step in p.u. ratio |
| 46 | `OLTC_TAP_MIN` | minimum tap ratio |
| 47 | `OLTC_TAP_MAX` | maximum tap ratio |
| 48 | `OLTC_DVDTAP` | local voltage sensitivity to tap movement |
| 49 | `OLTC_TAP_MOVES` | cumulative tap moves in the current simulation state |
| 50 | `OLTC_LAST_MOVE` | last tap move direction, -1, 0, or 1 |

## Data policy

Input MATPOWER cases are not required to include these columns. Missing columns
are initialized to zero. When OLTC control is later enabled, missing engineering
values should be filled from `typicalValues.oltcValues()` and missing regulated
buses should be inferred using the configured rule.

## Default configuration

The config files define the experiment switches, while `typicalValues` stores
engineering defaults:

- `cp.oltc.enable = 0`
- `cp.oltc.mode = 'limited'`
- `cp.oltc.maxSteps = 2`
- `cp.oltc.candidateMode = 'tap_nonunit'`
- `cp.oltc.regBusMode = 'lower_voltage'`
- `cp.oltc.vSetMode = 'initial_voltage'`
- `cp.oltc.useSensitivity = 1`

The first recommended active mode is `limited` with `maxSteps = 2`, because it
represents a small number of delayed tap actions per cascade stage rather than a
fully settled long-time voltage-control response.
