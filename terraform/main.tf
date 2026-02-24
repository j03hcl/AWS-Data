data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# ── Networking ─────────────────────────────────────────────────────────────────
module "networking" {
  source = "./modules/networking"

  project_name = var.project_name
  environment  = var.environment
  vpc_cidr     = var.vpc_cidr
  your_ip_cidr = var.your_ip_cidr
  aws_region   = var.aws_region
}

# ── S3 DataLake ────────────────────────────────────────────────────────────────
module "s3_datalake" {
  source = "./modules/s3_datalake"

  project_name       = var.project_name
  environment        = var.environment
  account_id         = data.aws_caller_identity.current.account_id
  raw_table_prefixes = var.raw_table_prefixes
}

# ── IAM Roles ──────────────────────────────────────────────────────────────────
module "iam" {
  source = "./modules/iam"

  project_name              = var.project_name
  environment               = var.environment
  aws_region                = var.aws_region
  account_id                = data.aws_caller_identity.current.account_id
  raw_bucket_arn            = module.s3_datalake.raw_bucket_arn
  silver_bucket_arn         = module.s3_datalake.silver_bucket_arn
  gold_bucket_arn           = module.s3_datalake.gold_bucket_arn
  scripts_bucket_arn        = module.s3_datalake.scripts_bucket_arn
  airflow_bucket_arn        = module.s3_datalake.airflow_bucket_arn
  depends_on = [module.s3_datalake]
}

# ── Lake Formation ─────────────────────────────────────────────────────────────
module "lake_formation" {
  source = "./modules/lake_formation"

  project_name             = var.project_name
  caller_arn               = data.aws_caller_identity.current.arn
  glue_role_arn            = module.iam.glue_role_arn
  redshift_role_arn        = module.iam.redshift_role_arn
  airflow_ec2_role_arn     = module.iam.airflow_ec2_role_arn
  lf_registration_role_arn = module.iam.lf_registration_role_arn
  raw_bucket_arn           = module.s3_datalake.raw_bucket_arn
  silver_bucket_arn        = module.s3_datalake.silver_bucket_arn
  gold_bucket_arn          = module.s3_datalake.gold_bucket_arn
  raw_database_name        = "${var.redshift_db_name}_raw"
  silver_database_name     = "${var.redshift_db_name}_silver"
  gold_database_name       = "${var.redshift_db_name}_gold"

  depends_on = [module.iam, module.s3_datalake]
}

# ── Glue ──────────────────────────────────────────────────────────────────────
module "glue" {
  source = "./modules/glue"

  project_name            = var.project_name
  glue_role_arn           = module.iam.glue_role_arn
  raw_bucket_name         = module.s3_datalake.raw_bucket_name
  silver_bucket_name      = module.s3_datalake.silver_bucket_name
  gold_bucket_name        = module.s3_datalake.gold_bucket_name
  scripts_bucket_name     = module.s3_datalake.scripts_bucket_name
  raw_database_name       = module.lake_formation.raw_database_name
  silver_database_name    = module.lake_formation.silver_database_name
  gold_database_name      = module.lake_formation.gold_database_name
  private_subnet_id       = module.networking.private_subnet_ids[0]
  redshift_sg_id          = module.networking.redshift_sg_id
  redshift_endpoint       = module.redshift.workgroup_endpoint
  redshift_admin_username = module.redshift.redshift_admin_username
  redshift_admin_password = module.redshift.redshift_admin_password
  redshift_db_name        = module.redshift.redshift_db_name
  redshift_workgroup_name = module.redshift.workgroup_name
  worker_type             = var.glue_worker_type
  num_workers             = var.glue_num_workers
  job_timeout_minutes     = var.glue_timeout_minutes
  raw_table_prefixes      = var.raw_table_prefixes
  gold_table_prefixes     = var.gold_table_prefixes

  depends_on = [module.lake_formation, module.redshift]
}

# ── Redshift Serverless ────────────────────────────────────────────────────────
module "redshift" {
  source = "./modules/redshift"

  project_name    = var.project_name
  environment     = var.environment
  subnet_ids      = module.networking.private_subnet_ids
  security_group_ids = [module.networking.redshift_sg_id]
  redshift_role_arn  = module.iam.redshift_role_arn
  base_capacity      = var.redshift_base_capacity
  db_name            = var.redshift_db_name
  admin_username     = var.redshift_admin_username

  depends_on = [module.networking, module.iam]
}

# ── Airflow en EC2 t2.micro ────────────────────────────────────────────────────
module "airflow_ec2" {
  source = "./modules/airflow_ec2"

  project_name                  = var.project_name
  environment                   = var.environment
  aws_region                    = var.aws_region
  public_subnet_id              = module.networking.public_subnet_id
  airflow_sg_id                 = module.networking.airflow_sg_id
  airflow_instance_profile_name = module.iam.airflow_instance_profile_name
  airflow_bucket_name           = module.s3_datalake.airflow_bucket_name
  ssh_public_key                = var.ssh_public_key
  raw_bucket_name               = module.s3_datalake.raw_bucket_name
  raw_crawler_name              = module.glue.raw_crawler_name
  silver_crawler_name           = module.glue.silver_crawler_name
  gold_crawler_name             = module.glue.gold_crawler_name
  bronze_to_silver_job_name     = module.glue.bronze_to_silver_job_name
  silver_to_gold_job_name       = module.glue.silver_to_gold_job_name
  redshift_loader_job_name      = module.glue.redshift_loader_job_name

  depends_on = [module.networking, module.iam, module.s3_datalake, module.glue]
}

# ── AWS DataZone (habilitado si enable_datazone = true) ───────────────────────
module "datazone" {
  source = "./modules/datazone"
  count  = var.enable_datazone ? 1 : 0

  project_name         = var.project_name
  environment          = var.environment
  aws_region           = var.aws_region
  account_id           = data.aws_caller_identity.current.account_id
  gold_database_name   = module.lake_formation.gold_database_name
  silver_database_name = module.lake_formation.silver_database_name
  gold_bucket_arn      = module.s3_datalake.gold_bucket_arn
  silver_bucket_arn    = module.s3_datalake.silver_bucket_arn

  depends_on = [module.lake_formation, module.glue]
}

# ── Snowflake (habilitado si enable_snowflake = true) ──────────────────────────
module "snowflake" {
  source = "./modules/snowflake"
  count  = var.enable_snowflake ? 1 : 0

  gold_bucket_name = module.s3_datalake.gold_bucket_name
  gold_bucket_arn  = module.s3_datalake.gold_bucket_arn
  aws_account_id   = data.aws_caller_identity.current.account_id
  aws_region       = var.aws_region
  username         = var.snowflake_username
  password         = var.snowflake_password

  depends_on = [module.s3_datalake]
}
