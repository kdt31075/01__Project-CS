# F-02-Create Activity_wide
# Update :  2026-01-06
#

# Clean up
  rm(list = ls()) # remove all objects
  gc() # call Garbage Collector and reclaim the memory used by the deleted objects.

# Load packages
  pacman::p_load(dplyr, tidyverse, here, data.table, tools, beepr, arrow, fs,
               lubridate, timeDate, DBI, googleCloudStorageR, bigrquery)


# LOADING   --------------------------------------------------------------------
  base_path   <- fs::path('D:/Documents/12__Projects/01__Project-CS')
  input_path  <- fs::path(base_path, '01.01__Data/01.01.01__Raw Data/KBO_parquet/2020-12')
  report_path <- fs::path(base_path, '01.03__Query results')
  query_path  <- fs::path(base_path, '/01.01__Data/01.01.02__Processed Data/SubPro_03/2020-12')
  
  file_name <- 'Activity.parquet'
  parquet_path <- fs::path(input_path, file_name)
  tmp_activity <- as.data.table(read_parquet(parquet_path)) 
  # tmp_activity_backup <- copy(tmp_activity)
 
# Wrangling table tmp_activity -------------------------------------------------
  # tmp_activity <- tmp_activity[
  #   substr(as.character(EntityNumber), 1, 2) %in% c("04","05","06","07","08")]
 
  tmp_activity[, NaceCode := ifelse(nchar(NaceCode) == 4,
                                  paste0("0", NaceCode),
                                  substr(NaceCode, 1, 5))]
  
  setkey(tmp_activity, EntityNumber, ActivityGroup)
  tmp_activity[, Latest := max(NaceVersion), by = key(tmp_activity)]
 
  
  tmp_activity <- tmp_activity[NaceVersion == Latest]
  tmp_activity <- tmp_activity[Classification == "MAIN"]
  tmp_activity[, c("Latest", "Classification") := NULL]
  
  tmp_activity <- tmp_activity[, ActivityGroup := fcase(
      ActivityGroup %in% c("BTW001", "1", "001"), "ncBTW",
      ActivityGroup %in% c("RSZ001", "6", "006"), "ncRSZ",
      ActivityGroup %in% c("OLK001", "3", "003"), "ncOLK",
      ActivityGroup %in% c("FOA001", "4", "004"), "ncFOA",
      ActivityGroup %in% c("AGO001", "7", "007"), "ncAGO",
      ActivityGroup %in% c("PPO001", "5", "005"), "ncPPO",
      ActivityGroup %in% c("EDR001", "2", "002"), "ncEDR",
      default = NA_character_
    )]

    tmp_activity_wide <- dcast(
    data = tmp_activity, 
    EntityNumber ~ ActivityGroup, 
    value.var = "NaceCode",
    fun.aggregate = function(x) {
      # unique() verwijdert dubbelen, paste() zet ze achter elkaar met een komma
      paste(unique(x), collapse = ", ")
    }
  )
 
  cols <- c("ncOLK", "ncBTW", "ncRSZ", "ncEDR", "ncPPO", "ncSCO", "ncPOR")
  
  # Loop over de kolommen en vervang "" door NA
  for (col in cols) {
    set(tmp_activity_wide, i = which(tmp_activity_wide[[col]] == ""), j = col, value = NA_character_)
  }
  
  # Uitvoeren coalesce
  tmp_activity_wide[, my_nc := do.call(fcoalesce, .SD), .SDcols = cols]
  
  # rm(tmp_activity)
  
  # Neem de eerste NaceCode als er meerdere in die groep stonden
  # Hoe dit werkt:
  #   sub(): Deze functie zoekt naar een patroon en vervangt het.
  #  ",.*": Dit is een stukje "Regular Expression" (Regex).
  #  , zoekt naar de eerste komma die hij tegenkomt.
  #  .* betekent: "selecteer alles wat daarna komt".
  #  "": We vervangen de komma en alles daarna door 'niets'. Hierdoor blijft alleen de eerste NaceCode over.
  #  NA-veilig: Als er geen komma in de cel staat (omdat er maar één code was) of als de cel NA is, laat deze functie de waarde gewoon met rust.
  
  tmp_activity_wide[, my_nc_1 := sub(",.*", "", my_nc)]
  
  table_cols <- c("EntityNumber", "my_nc_1", "my_nc", cols)
  setcolorder(tmp_activity_wide, table_cols)
  
  test <- tmp_activity_wide[, .N]
    
  
  # Opslaan tmp_activity_wide
  file_name = "F-02-Activity_wide.parquet"
  parquet_path <- fs::path(query_path, file_name)
  write_parquet(tmp_activity_wide, parquet_path)

  
  tmp_activity_2col <- tmp_activity_wide[, .(EntityNumber, my_nc_1)]
  
  # Opslaan tmp_activity_wide_2col
  file_name = "F-02-Activity_2col.parquet"
  parquet_path <- fs::path(query_path, file_name)
  write_parquet(tmp_activity_2col, parquet_path)
