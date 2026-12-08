# MQTT contract

DeskPulse only **subscribes**. The phone never publishes, so it cannot affect
the PC. A desktop agent running on the PC publishes everything below.

The convention follows `robotcell-twin`: every topic lives under a
configurable prefix (default `deskpulse`), payloads are JSON with an optional
`ts` in milliseconds since epoch, and there is a retained status topic that
doubles as the agent's MQTT Last Will.

| Topic | Payload | Retained | Suggested rate |
|---|---|---|---|
| `deskpulse/pc/cpu` | [cpu.json](../agent/examples/cpu.json) | no | 1 s |
| `deskpulse/pc/gpu` | [gpu.json](../agent/examples/gpu.json) | no | 1 s |
| `deskpulse/pc/ram` | [ram.json](../agent/examples/ram.json) | no | 1 s |
| `deskpulse/pc/storage` | [storage.json](../agent/examples/storage.json) | yes | 60 s |
| `deskpulse/pc/network` | [network.json](../agent/examples/network.json) | no | 1 s |
| `deskpulse/claude/usage` | [claude_usage.json](../agent/examples/claude_usage.json) | yes | 10 s or on change |
| `deskpulse/claude/session` | [claude_session.json](../agent/examples/claude_session.json) | no | on change |
| `deskpulse/claude/limits` | [claude_limits.json](../agent/examples/claude_limits.json) | yes | 60 s or on change |
| `deskpulse/agent/status` | `online` / `offline`, or [agent_status.json](../agent/examples/agent_status.json) | yes (LWT `offline`) | on connect |

The app marks a section stale when it has not been refreshed for 5 s (configurable
in Settings), so fast topics must be published at least that often even when
nothing changes. Retained topics are shown immediately after connecting.

Every topic can be overridden individually in Settings → Telemetry.

## Rules for payloads

- Numbers may be JSON numbers or numeric strings.
- Optional fields can be omitted; the UI shows `--` for missing values.
- Percentages are clamped to 0..100.
- A payload that fails validation is ignored and the last valid value stays on
  screen. It never crashes the app.
- Times (`ts`, `started_at`, `resets_at`, ...) accept epoch milliseconds, epoch
  seconds or ISO-8601.

## Hardware

### `pc/cpu`
| Field | Type | Required |
|---|---|---|
| `usage` | % | yes |
| `temp` | °C | no |
| `freq_ghz` | GHz | no |
| `cores`, `threads` | int | no |
| `name` | string | no |
| `per_core` | list of % | no |

### `pc/gpu`
`usage` (required), `name`, `temp`, `vram_used_gb`, `vram_total_gb`, `clock_mhz`, `power_w`.

### `pc/ram`
`used_gb`, `total_gb` (both required, `total_gb` > 0).

### `pc/storage`
`drives`: list of `{ name, label?, used_gb, total_gb }`.

### `pc/network`
`down_mb_s`, `up_mb_s` (megabytes per second, required), `session_down_gb`,
`session_up_gb`, `iface`.

## Claude

DeskPulse does not read the Claude account by itself. The agent decides where
the numbers come from (for example the Claude Code session logs under
`~/.claude/projects/*.jsonl`, which record input and output tokens per message).

### `claude/usage`
- `model`: model in use. When omitted, the model configured in Settings is used.
- `periods`: `session`, `today`, `week`, `month`, each `{ input, output, cache_read?, cost_usd? }`. At least one is required.
- `previous`: same shape, for the previous period (shown as comparisons).
- `by_model`: per period, a map of model id to totals.
- `hourly_today`: up to 24 totals, index 0 = 00:00.

When `cost_usd` is missing the app estimates it from
`lib/core/config/model_pricing.dart` (API prices; for a subscription plan this
is an API-equivalent figure, not what is billed).

### `claude/session`
One session object, or `{ "sessions": [ ... ] }`. Sessions are merged by `id`.
Required: `id`, `input`, `output`. Optional: `project`, `model`, `started_at`,
`last_activity_at`, `active`, `cache_read`, `cost_usd`. **Any other field is
kept and listed in the session details**, so new information needs no app change.

### `claude/limits`
`plan` and `windows`: list of `{ id, label, used_percent, resets_at }`, the
same information as the usage page of the Claude desktop app (current session,
weekly limits and when each one resets).

## Agent status
Plain text `online`, `offline` or `simulated`, or JSON `{ state, hostname?, version? }`.
Publish it retained on connect and set the same topic as the Last Will with
`offline`, retained.
