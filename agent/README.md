# Desktop agent (not implemented yet)

The agent is the program that runs on the PC and publishes telemetry to the
broker. The Flutter app is already complete for it: implementing the agent
needs no change to the app as long as it follows
[docs/mqtt-contract.md](../docs/mqtt-contract.md).

## What it has to do

1. Connect to the same broker as the app (TLS on 8883), with a Last Will of
   `offline` (retained) on `deskpulse/agent/status`, then publish `online`
   (retained).
2. Every second publish `pc/cpu`, `pc/gpu`, `pc/ram` and `pc/network`.
3. Every minute publish `pc/storage` (retained).
4. Publish Claude usage when it changes (`claude/usage`, `claude/session`,
   `claude/limits`).

Payload examples for every topic are in [examples/](examples/). The app's unit
tests parse these files, so they stay valid.

## Suggested stack

- **Python**: `psutil` (CPU, RAM, disks, network), `pynvml` (NVIDIA GPU),
  `paho-mqtt`. LibreHardwareMonitor or WMI for CPU temperature on Windows.
- **C++**: an option if a small native binary is preferred; the contract is the same.

For Claude usage, the most direct local source is the Claude Code session logs
(`~/.claude/projects/**/*.jsonl`), where each assistant message carries a
`usage` object with input, output and cache tokens.

## Quick manual test

With the app in REAL mode and connected, publish an example by hand:

```bash
mosquitto_pub -h <broker> -p 8883 --capath /etc/ssl/certs -u <user> -P <password> \
  -t deskpulse/pc/cpu -f agent/examples/cpu.json
```
