# Grower Bin Status Benchmark Charts

Generates a per-grower benchmark chart showing **% of bins tipped (packed) vs.
bins received**, split by storage type (CA / RA). Each grower can see how
their own packout progress compares to every other grower — with all other
growers anonymised as "Grower 1", "Grower 2", etc.

## What it does

1. Connects to the SQL Server production database (via ODBC) and pulls bins
   received and bins tipped, grouped by grower and storage type, for a given
   season.
2. Calculates `% tipped = Bins tipped / Bins received` for every grower /
   storage type combination, plus a volume-weighted average per storage type.
3. Builds a stable, randomised name → anonymised label map (`Grower 1`,
   `Grower 2`, ...) so the same peer keeps the same anonymised label across
   every chart in a given run.
4. For each grower, renders a column chart (faceted CA vs RA, one panel each)
   with:
   - the focal grower's own bar highlighted in colour and labelled with their
     real name and % value,
   - every other grower shown as a grey, anonymised bar,
   - a dashed reference line marking the overall average % tipped for that
     storage type,
   - bars ranked independently within each facet (highest % tipped at top).
5. Saves one PNG per grower to `grower_benchmark_charts/`.

## Requirements

- R (>= 4.1)
- Packages: `tidyverse`, `tidytext`, `scales`, `DBI`, `odbc`
- ODBC Driver 18 for SQL Server installed and configured on the machine
  running the script

```r
install.packages(c("tidyverse", "tidytext", "scales", "DBI", "odbc"))
```

## Configuration

Database credentials are read from environment variables — nothing is
hard-coded in the script. Set these before running (e.g. in a `.Renviron`
file, which should **not** be committed to this repo):

```
AZURE_SERVER=your-server.database.windows.net
AZURE_DATABASE=your-database-name
AZURE_UID=your-username
AZURE_PWD=your-password
```

The season is currently hard-coded via `SeasonID = 2013` in both SQL queries
— update this each season, or lift it out to a config variable at the top of
the script if you want to parameterise it.

## Usage

```r
source("grower_benchmark_charts.R")
```

Charts are written to `grower_benchmark_charts/<grower_name>.png` (one file
per grower, filenames slugified from the grower name).

## Notes

- **Anonymisation is reproducible, not permanent**: the script uses
  `set.seed(42)` so peer labels stay consistent across a single run, but the
  underlying name → label mapping is never written to disk. Anyone with
  access to the script and the source data could reconstruct the mapping —
  this protects against casual disclosure (e.g. in a report emailed to a
  grower), not against a determined lookup by someone with database access.
- **Colour palette** (`col_focal`, `col_other`, `col_avg`) matches the Rockit
  brand palette used elsewhere (e.g. the Grower Batch Report).
- RA storage is typically ~100% tipped for most growers by the time this is
  run, so the CA facet is usually where the meaningful variation — and the
  useful benchmarking signal — shows up.

## Known data caveats

Growers occasionally show 0% tipped in CA in the source data — worth a quick
sanity check against ABC/Snowflake before charts go out, in case it reflects
a reporting lag rather than genuinely un-packed fruit.
