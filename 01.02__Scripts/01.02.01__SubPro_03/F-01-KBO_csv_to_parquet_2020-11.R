# Identification -----------------------------------------------------------------------------------
# F-01-KBO_csv_to_parquet_2020-11.R
# kdt 2024-06-01  Update: 2026-01-04

# Data import from KBO
# Functionality :
# 1. Import raw data from KBO Tables  
# 2. Save as .parquet files 

# ==================================================================================================

# Clear all & Load packages ------------------------------------------------------------------------
  rm(list = ls()) # remove all objects
  gc() # call Garbage Collector and reclaim the memory used by the deleted objects.
  
  # Load packages
  pacman::p_load(dplyr, tidyverse, here, data.table, tools, beepr, glue, duckdb,
                 fs, lubridate, timeDate, DBI)
  
   

# Parameters -------------------------------------------------------------------------------------
  
  con <- dbConnect(duckdb::duckdb(), dbdir = "D:/Documents/09__Diversen/_93  DuckDB/cs")
  
  # Paths
  base_input_path <- 'D:/Documents/03__Coronasubsidies/10__Data Files/10.02  RawData_KBO/'
  base_output_path <- 'D:/Documents/12__Projects/01__Project-CS/01.01__Data/01.01.01__Raw Data/KBO_parquet/'
  output_folder <- '2020-11/'
  
  
  # 2020-12
  my_type <-  c('full','full', 'full')
  my_folder <-  c('2020-08', '2020-10', '2020-11')
  my_file <- c( 'denomination', 'establishment', 'activity', 'address', 'enterprise')
  my_key <- c('EntityNumber', 'EnterpriseNumber', 'EntityNumber','EntityNumber', 'EnterpriseNumber')
  

# -- FUNCTIONS -------------------------------------------------------------------------------------
 
  check_path <- function(base_input_path, subdir, folder, file) {
    p <- fs::path(base_input_path, subdir, folder, file)
    
    if (!fs::file_exists(p)) {
      warning("Bestand bestaat niet: ", p)
    }
    p
  }


  create_and_load <- function(con, my_load_file, my_load_path, schema = "main") {
    
    my_load_path <- normalizePath(my_load_path, winslash = "/")
    dbExecute(con,sprintf("
        CREATE OR REPLACE TABLE %s AS
        SELECT *
        FROM read_csv_auto('%s')"
        , my_load_file, my_load_path))
  }


  delete_files <- function(con, master, staging, key) {
    dbExecute(con, sprintf("
        DELETE FROM %s
        WHERE %s IN
        (SELECT %s FROM %s)"
        , master, key, key, staging))
  }  
  
  insert_files <- function(con, master, staging) {  
    dbExecute (con,sprintf("
        INSERT INTO %s
        SELECT * FROM %s"
        , master, staging))
  }


  remove_duplicates <-  function(con, master, key) {
    dbExecute(con, sprintf("
      WITH c1 AS (SELECT *, 
             ROW_NUMBER() OVER (PARTITION BY %s ORDER BY %s) rn
             FROM %s)
      SELECT * FROM c1 WHERE rn = 1;"
      , key, key, master))
  } 
  
  
  
  

# Pad-opbouw 0 Check if exists -------------------------------------------------


  for (i in seq_along(my_type)) {
    
    if (my_type[i] == "full") {
      my_subdir = "10.02.01  KBO_Full"
    } else {
      my_subdir = "10.02.02  KBO_Update"
    }
    
    for (j in seq_along(my_file)) {
      
      if (my_type[i] == "full") {
        master <- my_file[j]
        my_load_path <- check_path(base_input_path, subdir = my_subdir, folder = my_folder[i], file = paste0(master, '.csv'))
        
      } else {
        
        staging <- paste0(my_file[j], "_delete")
        my_load_path <- check_path(base_input_path, subdir = my_subdir, folder = my_folder[i], file = paste0(staging, '.csv'))
        
        staging <- paste0(my_file[j], "_insert")
        my_load_path <- check_path(base_input_path, subdir = my_subdir, folder = my_folder[i], file = paste0(staging, '.csv'))
      }
    }
  }
  cat('\n\n all necessary files available - processing continued')
  cat('\n\n')

  


# Main loop -- Execute DuckDB  -------------------------------------------------

  for (i in seq_along(my_type)) {
    
    if (my_type[i] == "full") {
      my_subdir = "10.02.01  KBO_Full"
    } else {
      my_subdir = "10.02.02  KBO_Update"
    }
    
    for (j in seq_along(my_file)) {
      
       master = my_file[j]  
       if (my_type[i] == "full") {
            if (i == 1) {
                master <- my_file[j]
                my_load_path <- fs::path(base_input_path, my_subdir, my_folder[i], paste0(master, '.csv'))
                remove_duplicates(con, master, my_key[j])
                print(my_load_path)
                create_and_load (con, master, my_load_path) 
            } else {
               master <- rbind(master, my_file[j])
               my_load_path <- fs::path(base_input_path, my_subdir, my_folder[i], paste0(master, '.csv'))
               print(my_load_path)
               create_and_load (con, master, my_load_path)
               }
               
       } else {
            
            staging <- paste0(my_file[j], "_delete")
            my_load_path <- fs::path(base_input_path, my_subdir, my_folder[i], paste0(staging, '.csv'))
            print(my_load_path)
            create_and_load(con, staging, my_load_path) 
            delete_files(con, my_file[j], staging, my_key[j])
            
            staging <- paste0(my_file[j], "_insert")
            my_load_path <- fs::path(base_input_path, my_subdir, my_folder[i], paste0(staging, '.csv'))
            print(my_load_path)
            create_and_load(con, staging, my_load_path)
            insert_files(con, my_file[j], staging)
            
       }
    }
  }
  
# -- Save files to parquet.files -----------------------------------------------
 
  # Check output-path
    p <- fs::path(base_output_path, output_folder)
    
    if (!fs::dir_exists(p)) {
      cat("\nOutput path bestaat niet: ", p, "\n")
      fs::dir_create(p, recurse = TRUE)
      cat('Path aangemaakt')
    }

  
  for (j in seq_along(my_file)) {
    
    output_file <- fs::path(
      base_output_path,
      output_folder,
      paste0(my_file[j], ".parquet")
    )
    
    sql <- sprintf(
      "COPY (SELECT * FROM %s) TO %s (FORMAT PARQUET);",
      DBI::dbQuoteIdentifier(con, my_file[j]),
      DBI::dbQuoteString(con, output_file)
    )
    
    dbExecute(con, sql)
  }
  
  
  
  
# -- End ---  
  
dbDisconnect(con, shutdown = TRUE)


