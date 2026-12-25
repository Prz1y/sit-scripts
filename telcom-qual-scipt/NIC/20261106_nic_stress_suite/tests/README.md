# Archived NIC stress unit tests

These tests exercise affinity, bonding, controller, IPv6, firewall, traffic and result review logic without deploying a test run.

## How to use

From the package root run `python3 -m unittest discover -s tests`.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [test_affinity.py](test_affinity.py) | Verifies the suite's affinity logic. | Run through the unit-test discovery command above. |
| [test_bonding.py](test_bonding.py) | Verifies the suite's bonding logic. | Run through the unit-test discovery command above. |
| [test_controller.py](test_controller.py) | Verifies the suite's controller logic. | Run through the unit-test discovery command above. |
| [test_ipv6.py](test_ipv6.py) | Verifies the suite's ipv6 logic. | Run through the unit-test discovery command above. |
| [test_ipv6_firewall.py](test_ipv6_firewall.py) | Verifies the suite's ipv6 firewall logic. | Run through the unit-test discovery command above. |
| [test_review.py](test_review.py) | Verifies the suite's review logic. | Run through the unit-test discovery command above. |
| [test_traffic.py](test_traffic.py) | Verifies the suite's traffic logic. | Run through the unit-test discovery command above. |
| [test_tuning.py](test_tuning.py) | Verifies the suite's tuning logic. | Run through the unit-test discovery command above. |
