# Copyright 2026 European Medicines Agency
#
# This software is developed by the DARWIN EU Coordination Centre
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#
# This study code contains unmodified open-source dependencies.


renv::activate()
renv::restore()

# we are using the dev version of omopgenerics as a
# workaround for character encoding issue on bifap
packageVersion("omopgenerics")
# the previous line should print out 0.2.3.9000

library(CDMConnector)
library(dplyr)


con <- DBI::dbConnect(RPostgres::Postgres(),
                      dbname = Sys.getenv("DBMS_NAME"),
                      host = Sys.getenv("DBMS_SERVER"),
                      user = Sys.getenv("DBMS_USERNAME"),
                      password = Sys.getenv("DBMS_PASSWORD"))

writeSchema <- Sys.getenv("WRITE_SCHEMA")
cdmSchema <- Sys.getenv("CDM_SCHEMA") 

cdmName <- "your cdm name here please" # Replace with the name of your CDM. use a short name with no spaces or special characters please.
minCellCount <- 5
cdmVersion <- "5.3" # can be 5.3 or 5.4
writePrefix <- paste0("temp", as.integer(Sys.time()) %% 1e4, "_")

cdm <- CDMConnector::cdmFromCon(
  con, 
  cdmSchema = cdmSchema,
  writeSchema = writeSchema,
  cdmVersion = cdmVersion,
  writePrefix = writePrefix,
  cdmName = cdmName)

outputFolder <- here::here(paste0(cdmName, "_ild_output"))
fs::dir_create(outputFolder)

source("runStudy.R")

cdmDisconnect(cdm)


