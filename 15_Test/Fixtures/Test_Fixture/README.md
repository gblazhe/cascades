# Cascades automated-test fixture

`System.xlsx` is a frozen power-system input fixture used by the automated
tests and frequency-control checks under `15_Test`. It is not intended for
power-system studies, benchmarking, or use as a template for new datasets.

## Origin

The fixture was derived from `10_Power_system/IEEE118_RRE/System.xlsx`. It retains the
source system's static data and stores original IEEE118_RRE profile hour 347
as test hour 1. For the source-system description and citations, see
[IEEE118_RRE description](../../../16_Documents/Power_systems/IEEE118_RRE_Description.pdf).

## Maintenance

Do not modify this fixture for a study. Create or copy a different power-system
folder under a new name instead.

Any intentional change to this fixture must be reviewed together with
the tests that use it, because it can change the expected AC, DC,
reserve, contingency, and OLTC results.

## Files

- `System.xlsx`: fixed one-hour input fixture.
- `README.md`: provenance and maintenance guidance.

## Licensing and attribution

Repository licensing is provided in `../../../LICENSE`. This README records the
fixture's provenance but does not replace the source-system citations or alter
the licensing terms of any upstream data.
