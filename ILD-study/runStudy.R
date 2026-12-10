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


library(dplyr)
logger <- log4r::logger(
  threshold = "INFO", 
  appenders = list(log4r::console_appender(), 
                   log4r::file_appender(file.path(outputFolder, "log.txt"))))

# Cohort generation -----
log4r::info(logger, "generate cohorts")
cohortSet <- readCohortSet(here::here("cohorts"))

cdm <- generateCohortSet(cdm, cohortSet, name = "ild_cohort0", overwrite = T)

cnts <- settings(cdm$ild_cohort0) %>% 
  left_join(cohortCount(cdm$ild_cohort0), by = "cohort_definition_id")

for (i in seq_len(nrow(cnts))) {
  log4r::info(logger, glue::glue("{cnts[i,1]}-{cnts[i,2]}: records={cnts[i,3]} subjects={cnts[i,4]}"))
}

if (sum(cnts$number_subjects) == 0) {
  log4r::info(logger, "All study cohorts are empty.")
  rlang::abort("Stopping study since there are no patients in the cohort.")
}

log4r::info(logger, "get concepts in concept sets")
# debugonce(CodelistGenerator::codesFromConceptSet)
# debugonce(CodelistGenerator:::addDetails)
concepts <- CodelistGenerator::codesFromConceptSet(cdm = cdm, 
                                                   path = here::here("concept_sets"),
                                                   type = "codelist_with_details")

# purrr::map(concepts, ~filter(., domain_id == "Regimen")) %>%
#   purrr::discard(~nrow(.) == 0) %>%
#   names()

# exclude regimen domain concepts since they are not supported by PatientProfiles
concepts <- purrr::map(concepts, ~filter(., domain_id != "Regimen") %>% pull("concept_id")) 
names(concepts) <- snakecase::to_snake_case(names(concepts)) 

log4r::info(logger, "add analytic columns to cohort table")

cdm$ild_cohort <- cdm$ild_cohort0 %>%
  PatientProfiles::addDemographics(
    ageGroup = list(c(0,17), c(18,39), c(40,59), c(60,79), c(80,150)),
    dateOfBirth = FALSE,
    priorObservation = FALSE,
    futureObservation = FALSE
  ) %>%
  # PatientProfiles::addConceptIntersectFlag(conceptSet = concepts,
  #                                          window = c(-365, 0),
  #                                          nameStyle = "{concept_name}") %>% 
  dplyr::compute(temporary = F, name = "ild_cohort", overwrite = T) %>%
  omopgenerics::newCohortTable()

log4r::info(logger, "save cohort_counts.csv")
dplyr::full_join(settings(cdm$ild_cohort), 
                 cohortCount(cdm$ild_cohort),
                 by = "cohort_definition_id") %>% 
  readr::write_csv(file.path(outputFolder, "cohort_counts.csv"))

log4r::info(logger, "save cdm_snapshot.csv")
snapshot(cdm) %>% 
  readr::write_csv(file.path(outputFolder, "cdm_snapshot.csv"))

# Incidence ----
log4r::info(logger, "generate incidence denominator")
cdm <- IncidencePrevalence::generateDenominatorCohortSet(
  cdm, 
  name = "denom",
  cohortDateRange = as.Date(c("2010-01-01", "2022-12-31")),
  ageGroup = list(c(0,17), c(18,39), c(40,59), c(60,79), c(80,150)),
  sex = c("Male", "Female", "Both"),
  daysPriorObservation = 365,
  requirementInteractions = TRUE
)

log4r::info(logger, "calculate incidence")
inc <- IncidencePrevalence::estimateIncidence(
  cdm, 
  denominatorTable = "denom", 
  outcomeTable = "ild_cohort0",
  interval = "years",
  denominatorCohortId = NULL,
  outcomeCohortId = NULL,
  completeDatabaseIntervals = TRUE,
  outcomeWashout = Inf,
  repeatedEvents = FALSE,
  minCellCount = minCellCount)

log4r::info(logger, "export incidence")
readr::write_csv(inc, file.path(outputFolder, "ild_incidence.csv"))
readr::write_csv(attr(inc, "settings"), file.path(outputFolder, "ild_incidence_settings.csv"))
readr::write_csv(attr(inc, "attrition"), file.path(outputFolder, "ild_incidence_attrition.csv"))

# Characterization ----
log4r::info(logger, "summarise characteristics")
chr <- CohortCharacteristics::summariseCharacteristics(
  cdm$ild_cohort,
  strata = list("age_group", "sex"),
  conceptIntersectFlag = list(conceptSet = concepts, window = list(c(-365,0))),
  ageGroup = list(c(0,17), c(18,39), c(40,59), c(60,79), c(80,150)))

omopgenerics::exportSummarisedResult(
  chr,
  minCellCount = minCellCount,
  fileName = "chr_results.csv",
  path = outputFolder
)

log4r::info(logger, "summarise large scale characteristics")
ls_chr <- CohortCharacteristics::summariseLargeScaleCharacteristics(
  cdm$ild_cohort,
  strata = list("age_group", "sex"),
  eventInWindow = "condition_occurrence",
  episodeInWindow = "drug_exposure",
  window = list(c(-365,0)),
  minimumFrequency = 0.01
)

omopgenerics::exportSummarisedResult(
  chr, ls_chr,
  minCellCount = minCellCount,
  fileName = "ls_chr_results.csv",
  path = outputFolder
)

# Survival ----

log4r::info(logger, "create death cohort")
cdm <- CohortSurvival::generateDeathCohortSet(
  cdm, name = "death_cohort", cohortTable = "ild_cohort"
)

log4r::info(logger, "run survival analysis")
ild_death <- CohortSurvival::estimateSingleEventSurvival(
  cdm,
  targetCohortTable = "ild_cohort",
  outcomeCohortTable = "death_cohort",
  strata = list("age_group", "sex")
)

omopgenerics::exportSummarisedResult(
  ild_death,
  minCellCount = minCellCount,
  fileName = "survival_results.csv",
  path = outputFolder
)

log4r::info(logger, "done!")


