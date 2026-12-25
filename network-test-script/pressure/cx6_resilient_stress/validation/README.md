# CX6 resilience validation

Unit tests simulate transport errors, lease expiration, and recovery behavior without touching real NICs. `fault_control.py` wraps `controller.py` to inject a controlled status-channel outage during a validation run.

## Commands

Run from the parent directory (`network-test-script/pressure/cx6_resilient_stress/`):

```bash
# Unit tests (no live hardware needed)
python3 -m unittest discover -s validation

# Controlled transport fault injection (only with fault_validation.json on an assigned validation pair)
CX6_FAULT_EVIDENCE=<evidence.json> CX6_FAULT_SECONDS=95 \
  python3 validation/fault_control.py run --mode smoke --profile profiles/fault_validation.json --case physical
```

- `CX6_FAULT_EVIDENCE`: required output JSON path where `fault_control.py` records the injected outage metadata and original job PIDs.
- `CX6_FAULT_SECONDS`: outage duration in seconds (default `95`).

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [test_resilience.py](test_resilience.py) | Verifies lease coverage, retry behavior, ControlMaster options, and monitoring failure handling using mocks. | `python3 -m unittest discover -s validation` from the parent directory. |
| [fault_control.py](fault_control.py) | Wraps `controller.py` and raises `TransportUnavailable` on peer `traffic.status` calls for `CX6_FAULT_SECONDS`. | Validation-only wrapper; never use for formal acceptance runs. |
