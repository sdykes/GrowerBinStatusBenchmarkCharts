library(tidyverse)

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

#write_csv(BinStatus, "BinStatus.csv")
