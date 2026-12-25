# SPECPower sampling workflow

The SUT runs FIO, SPECPower and telemetry. The controller runs the meter or PTDaemon sampler, retrieves CSVs and fills the record workbook.

## How to use

Set the test-drive selection and SUT runtime in the SUT directory. Start the corresponding controller sampler, start the SUT run, then stop and pull the recorded artifacts before filling the template.

## Subdirectories

- [Controller-side meter and report](controller/README.md)
- [SUT power sampling and load](sut/README.md)
