# G-01-Stats
# 2025-12-14  Update 2026-02-17

  rm(list = ls()) # remove all objects
  gc() # call Garbage Collector and reclaim the memory used by the deleted objects.

# Load packages
  pacman::p_load(dplyr, tidyverse, here, data.table, tools, beepr, arrow, fs,
               lubridate, timeDate, DBI, googleCloudStorageR, bigrquery)


# LOADING   --------------------------------------------------------------------

  input_path  <- "D:/Documents/12__Projects/01__Project-CS/01.01__Data/01.01.02__Processed Data/SubPro_03/2020-12"
  nace_path   <- "D:/Documents/12__Projects/01__Project-CS/01.01__Data/01.01.02__Processed Data"
  query_path <- fs::path("D:/Documents/12__Projects/01__Project-CS/01.01__Data/01.01.02__Processed Data/SubPro_03/2020-12/csv")
  
  
  my_file <- "NaceCode_P1.csv"
  my_path <- fs::path(nace_path, my_file)
  tmp_0 <- as.data.table(fread(my_path))
  
  my_name <- 'F-03-kbo_full_2020-12-31.parquet'
  my_path <- file.path(input_path, my_name)
  tmp_kbo <- as.data.table(read_parquet(my_path))
  
  my_name <- 'F-03-cs_full_2020-12-31.parquet'
  my_path <- file.path(input_path, my_name)
  tmp_cs <- as.data.table(read_parquet(my_path))
  

# SUMMARIZING  ------------------------------------------------------------------
# -- KBO & CS undifferentiated 
  tmp_kbo_ <- tmp_kbo[, .N, by = P1]
  setorder(tmp_kbo_, P1)
 
  tmp_cs_  <- tmp_cs[, .N, by = P1]
  setorder(tmp_cs_, P1)
  
  my_file <- 'G-01-KBO_P1.csv'
  my_path <- file.path(query_path, my_file)
  write.csv(tmp_kbo_, my_path)
  
  my_file <- 'G-01-CS_P1.csv'
  my_path <- file.path(query_path, my_file)
  write.csv(tmp_cs_, my_path)
  
  

# -- TypeOfEnterprise ----------------------------------------------------------
  tmp_TOE_kbo <- tmp_kbo[, .(EntityNumber = .N), by = .(P1, TypeOfEnterprise)]
  tmp_TOE_kbo_wide <- dcast(tmp_TOE_kbo, P1 ~ TypeOfEnterprise, value.var = 'EntityNumber', fill = 0)
  
  tmp_TOE_cs <- tmp_cs[, .(EntityNumber = .N), by = .(P1, TypeOfEnterprise)]
  tmp_TOE_cs_wide <- dcast(tmp_TOE_cs, P1 ~ TypeOfEnterprise, value.var = 'EntityNumber', fill = 0)
  
  my_file <- 'G-01-KBO_P1_TOE.csv'
  my_path <- file.path(query_path, my_file)
  write.csv(tmp_TOE_kbo_wide, my_path)
  
  my_file <- 'G-01-CS_P1_TOE.csv'
  my_path <- file.path(query_path, my_file)
  write.csv(tmp_TOE_cs_wide, my_path)
  
  
  
# -- Juridical Situation -------------------------------------------------------
  tmp_JS_kbo <- tmp_kbo[, .(EntityNumber = .N), by = .(P1, JuridicalSituation)]
  tmp_JS_kbo_wide <- dcast(tmp_JS_kbo, P1 ~ JuridicalSituation, value.var = 'EntityNumber', fun.aggregate = sum, fill = 0)

  tmp_JS_cs <- tmp_cs[, .(EntityNumber = .N), by = .(P1, JuridicalSituation)]
  tmp_JS_cs_wide <- dcast(tmp_JS_cs, P1 ~ JuridicalSituation, value.var = 'EntityNumber', fun.aggregate = sum, fill = 0)

  my_file <- 'G-01-KBO_P1_JS.csv'
  my_path <- file.path(query_path, my_file)
  write.csv(tmp_JS_kbo_wide, my_path)
  
  my_file <- 'G-01-CS_P1_JS.csv'
  my_path <- file.path(query_path, my_file)
  write.csv(tmp_JS_cs_wide, my_path)
  
  
# -- Juridical Form ------------------------------------------------------------
  tmp_JF_kbo <- tmp_kbo[, .(EntityNumber = .N), by = .(P1, JuridicalForm)]
  tmp_JF_kbo_wide <- dcast(tmp_JF_kbo, P1 ~ JuridicalForm, value.var = 'EntityNumber', fun.aggregate = sum, fill = 0)
  
  tmp_JF_cs <- tmp_cs[, .(EntityNumber = .N), by = .(P1, JuridicalForm)]
  tmp_JF_cs_wide <- dcast(tmp_JF_cs, P1 ~ JuridicalForm, value.var = 'EntityNumber', fun.aggregate = sum, fill = 0)
  
  my_file <- 'G-01-KBO_P1_JF.csv'
  my_path <- file.path(query_path, my_file)
  write.csv(tmp_JF_kbo_wide, my_path)
  
  my_file <- 'G-01-CS_P1_JF.csv'
  my_path <- file.path(query_path, my_file)
  write.csv(tmp_JF_cs_wide, my_path)
  
 
# -- Leeftijdscat ------------------------------------------------------------
  tmp_Lt_kbo <- tmp_kbo[, .(EntityNumber = .N), by = .(P1, Leeftijdscat)]
  tmp_Lt_kbo_wide <- dcast(tmp_Lt_kbo, P1 ~ Leeftijdscat, value.var = 'EntityNumber', fun.aggregate = sum, fill = 0)
  
  tmp_Lt_cs <- tmp_cs[, .(EntityNumber = .N), by = .(P1, Leeftijdscat)]
  tmp_Lt_cs_wide <- dcast(tmp_Lt_cs, P1 ~ Leeftijdscat, value.var = 'EntityNumber', fun.aggregate = sum, fill = 0)

  my_file <- 'G-01-KBO_P1_Lt.csv'
  my_path <- file.path(query_path, my_file)
  write.csv(tmp_Lt_kbo_wide, my_path)
  
  my_file <- 'G-01-CS_P1_Lt.csv'
  my_path <- file.path(query_path, my_file)
  write.csv(tmp_Lt_cs_wide, my_path)
  
 
# -- JurSitCode ----------------------------------------------------------------
  tmp_JSC_kbo <- tmp_kbo[, .(EntityNumber = .N), by = .(P1, JurSitCode)]
  tmp_JSC_kbo_wide <- dcast(tmp_JSC_kbo, P1 ~ JurSitCode, value.var = 'EntityNumber', fun.aggregate = sum, fill = 0)

  tmp_JSC_cs <- tmp_cs[, .(EntityNumber = .N), by = .(P1, JurSitCode)]
  tmp_JSC_cs_wide <- dcast(tmp_JSC_cs, P1 ~ JurSitCode, value.var = 'EntityNumber', fun.aggregate = sum, fill = 0)

  my_file <- 'G-01-KBO_P1_JSC.csv'
  my_path <- file.path(query_path, my_file)
  write.csv(tmp_JSC_kbo_wide, my_path)

  my_file <- 'G-01-CS_P1_JSC.csv'
  my_path <- file.path(query_path, my_file)
  write.csv(tmp_JSC_cs_wide, my_path)
  
  
# -- Rechtsvorm ----------------------------------------------------------------
  tmp_RV_kbo <- tmp_kbo[, .(EntityNumber = .N), by = .(P1, Rechtsvorm)]
  tmp_RV_kbo_wide <- dcast(tmp_RV_kbo, P1 ~ Rechtsvorm, value.var = 'EntityNumber', fun.aggregate = sum, fill = 0)
  
  tmp_RV_cs <- tmp_cs[, .(EntityNumber = .N), by = .(P1, Rechtsvorm)]
  tmp_RV_cs_wide <- dcast(tmp_RV_cs, P1 ~ Rechtsvorm, value.var = 'EntityNumber', fun.aggregate = sum, fill = 0)
  
  my_file <- 'G-01-KBO_P1_RV.csv'
  my_path <- file.path(query_path, my_file)
  write.csv(tmp_RV_kbo_wide, my_path)
  
  my_file <- 'G-01-CS_P1_RV.csv'
  my_path <- file.path(query_path, my_file)
  write.csv(tmp_RV_cs_wide, my_path)
  
  