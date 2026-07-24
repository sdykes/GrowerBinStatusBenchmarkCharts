# =============================================================================
# Grower Bin Status Benchmark Charts
# -----------------------------------------------------------------------------
# For each grower, produces a lollipop chart showing % of bins tipped (packed)
# vs bins received, faceted by storage type (CA / RA), benchmarked against all
# other growers. The focal grower is named and highlighted; every other
# grower's name is anonymised as "Grower 1", "Grower 2", etc.
# =============================================================================

library(tidyverse)
library(tidytext)   # for reorder_within() / scale_y_reordered() - per-facet ordering
library(scales)

# -----------------------------------------------------------------------------
# 0. Download data from ABC
# -----------------------------------------------------------------------------

con <- DBI::dbConnect(odbc::odbc(),    
                      Driver = "ODBC Driver 18 for SQL Server", 
                      Server = Sys.getenv("AZURE_SERVER"),
                      Database = Sys.getenv("AZURE_DATABASE"),  
                      UID = Sys.getenv("AZURE_UID"),   
                      PWD = Sys.getenv("AZURE_PWD"),
                      Port = 1433
)

BinsReceived <- DBI::dbGetQuery(con,
                                "SELECT 
	ctg.CompanyName AS Grower
	,CASE
		WHEN StorageTypeID = 4 THEN 'CA'
		ELSE 'RA'
	END AS [Storage type]
	,SUM(BinQty) AS [Bins received]
FROM ma_Bin_UsageT AS bu
LEFT JOIN
	ma_Bin_DeliveryT AS bd
ON bd.BinDeliveryID = bu.BinDeliveryID
LEFT JOIN
	sw_FarmT AS fa
ON fa.FarmID = bd.FarmID
LEFT JOIN
	sw_CompanyT AS ctg
ON ctg.CompanyID = fa.GrowerCompanyID
WHERE bd.SeasonID = 2013
AND bd.PresizeFlag = 0
GROUP BY
	ctg.CompanyName
	,CASE
		WHEN StorageTypeID = 4 THEN 'CA'
		ELSE 'RA'
	END
ORDER BY ctg.CompanyName")

BinsTipped <- DBI::dbGetQuery(con,
                              "SELECT 
	ctg.CompanyName AS Grower
	,CASE
		WHEN StorageTypeID = 4 THEN 'CA'
		ELSE 'RA'
	END AS [Storage type]
	,SUM(BinQty) AS [Bins tipped]
FROM ma_Bin_UsageT AS bu
LEFT JOIN
	ma_Bin_DeliveryT AS bd
ON bd.BinDeliveryID = bu.BinDeliveryID
LEFT JOIN
	sw_FarmT AS fa
ON fa.FarmID = bd.FarmID
LEFT JOIN
	sw_CompanyT AS ctg
ON ctg.CompanyID = fa.GrowerCompanyID
WHERE SeasonID = 2013
AND GraderBatchID IS NOT NULL
AND bd.PresizeFlag = 0
GROUP BY
	ctg.CompanyName
	,CASE
		WHEN StorageTypeID = 4 THEN 'CA'
		ELSE 'RA'
	END
ORDER BY ctg.CompanyName
")

DBI::dbDisconnect(con)

BinStatus <- BinsReceived |>
  left_join(BinsTipped, by = c("Grower","Storage type")) |>
  mutate(`Bins tipped` = replace_na(`Bins tipped`,0))

# -----------------------------------------------------------------------------
# 1. Config
# -----------------------------------------------------------------------------

output_dir  <- "grower_benchmark_charts"

col_focal   <- "#a9342c"   # Rockit red - focal grower
col_other   <- "#526280"   # Rockit slate - anonymised peers (used with alpha)
col_avg     <- "#48762e"   # Rockit green - average reference line

set.seed(42)  # fixes the anonymised numbering so re-runs are reproducible

dir.create(output_dir, showWarnings = FALSE)

# -----------------------------------------------------------------------------
# 2. Load & prepare data
# -----------------------------------------------------------------------------

raw <- BinStatus |>
  rename(
    grower       = Grower,
    storage_type = `Storage type`,
    received     = `Bins received`,
    tipped       = `Bins tipped`
  ) |>
  mutate(pct_tipped = tipped / received)

# Friendly facet labels
storage_labels <- c(CA = "CA \u2014 Controlled Atmosphere", RA = "RA \u2014 Regular Atmosphere")

# Weighted average % tipped per storage type, for the reference line
averages <- raw %>%
  group_by(storage_type) %>%
  summarise(avg_pct = sum(tipped) / sum(received), .groups = "drop")

# -----------------------------------------------------------------------------
# 3. Build a stable anonymisation map (same "Grower N" label every time this
#    script runs, since we fix the seed above). Order is randomised so the
#    numbering doesn't leak information (e.g. isn't just alphabetical or
#    biggest-to-smallest).
# -----------------------------------------------------------------------------

all_growers <- sort(unique(raw$grower))
anon_order  <- sample(all_growers, length(all_growers))
anon_map <- tibble(
  grower     = anon_order,
  anon_label = paste0("Grower ", seq_along(anon_order))
)

# -----------------------------------------------------------------------------
# 4. Function to build one grower's benchmark chart
# -----------------------------------------------------------------------------

make_grower_chart <- function(focal_grower) {

  plot_data <- raw %>%
    left_join(anon_map, by = "grower") %>%
    mutate(
      is_focal   = grower == focal_grower,
      display_label = if_else(is_focal, focal_grower, anon_label)
    )

  p <- ggplot(plot_data, aes(
        x = reorder_within(display_label, pct_tipped, storage_type),
        y = pct_tipped
      )) +
    geom_col(aes(fill = is_focal, alpha = is_focal), width = 0.75) +
    geom_hline(
      data = averages, aes(yintercept = avg_pct),
      colour = col_avg, linetype = "dashed", linewidth = 0.5
    ) +
    geom_text(
      data = filter(plot_data, is_focal),
      aes(label = percent(pct_tipped, accuracy = 1)),
      hjust = -0.25, size = 3.3, colour = col_focal, fontface = "bold"
    ) +
    facet_wrap(~ storage_type, scales = "free_y",
               labeller = labeller(storage_type = storage_labels)) +
    scale_x_reordered() +
    scale_y_continuous(labels = percent_format(accuracy = 1),
                        limits = c(0, 1.08), expand = expansion(mult = c(0, 0.02))) +
    scale_fill_manual(values = c(`TRUE` = col_focal, `FALSE` = col_other), guide = "none") +
    scale_alpha_manual(values = c(`TRUE` = 1, `FALSE` = 0.75), guide = "none") +
    coord_flip() +
    labs(
      title = paste0(focal_grower, " \u2014 Bins Tipped as % of Bins Received"),
      subtitle = "Compared against all other growers (anonymised). Dashed line = overall average.",
      x = NULL, y = "% of bins tipped"
    ) +
    theme_minimal(base_size = 11) +
    theme(
      plot.title = element_text(face = "bold", colour = col_focal),
      plot.subtitle = element_text(colour = "grey40"),
      strip.text = element_text(face = "bold"),
      panel.grid.minor = element_blank(),
      axis.text.y = element_text(size = 7)
    )

  p
}

# -----------------------------------------------------------------------------
# 5. Loop over every grower, save one PNG each
# -----------------------------------------------------------------------------

for (g in all_growers) {

  chart <- make_grower_chart(g)

  safe_name <- g %>%
    str_to_lower() %>%
    str_replace_all("[^a-z0-9]+", "_") %>%
    str_replace_all("^_|_$", "")

  ggsave(
    filename = file.path(output_dir, paste0(safe_name, ".png")),
    plot = chart, width = 9, height = 5, dpi = 200, bg = "white"
  )
}

message("Done. Charts saved to: ", normalizePath(output_dir))
