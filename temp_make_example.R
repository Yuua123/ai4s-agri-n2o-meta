root <- 'C:/Users/15733/AppData/Roaming/Tencent/Marvis/User/oAN1i2bNuHpFm3mrHvX9JjFANr_o/workspace/conv_22f9f32deeae46369a19fd69c0b0c961/repo/ai4s-agri-n2o-meta'
d <- read.csv(file.path(root, "data", "derived", "valkama2024_n2o_input.csv"),
              stringsAsFactors = FALSE, check.names = FALSE)
set.seed(20261217)
keep <- c(which(d$moderator_om_type == "Compost"),
          which(d$moderator_om_type == "Biochar"),
          sample(which(d$moderator_om_type == "Crop residues"), 6))
sub <- d[sort(keep), ]
cols <- c("study_id","citation","outcome","treatment_mean","treatment_sd","n_treatment",
          "control_mean","control_sd","n_control","moderator_om_type","moderator_om_group",
          "moderator_om_cn","moderator_input_strategy","moderator_soil_texture","provenance")
out <- file.path(root, "skills", "agri-gas-meta-analysis", "data", "example",
                 "example_n2o_input.csv")
write.csv(sub[, cols], out, row.names = FALSE, na = "")
cat("rows =", nrow(sub), "\n")
print(table(sub$moderator_om_type))
