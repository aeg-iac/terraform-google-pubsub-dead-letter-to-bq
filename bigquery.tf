

resource "google_bigquery_dataset" "main" {
  count   = var.create_dataset ? 1 : 0
  project = var.project_id

  dataset_id    = var.dataset_id
  friendly_name = var.dataset_friendly_name
  location      = var.dataset_location
  labels        = var.dataset_labels
}

data "google_bigquery_dataset" "main" {
  count      = var.create_dataset ? 0 : 1
  project    = var.project_id
  dataset_id = var.dataset_id
}

resource "google_bigquery_table" "main" {
  dataset_id = var.create_dataset ? google_bigquery_dataset.main[0].dataset_id : data.google_bigquery_dataset.main[0].dataset_id
  table_id   = var.table_id

  schema = jsonencode([
    {
      "name" : "data",
      "type" : var.message_data_type
    },
    {
      "name" : "subscription_name",
      "type" : "STRING"
    },
    {
      "name" : "message_id",
      "type" : "STRING"
    },
    {
      "name" : "attributes",
      "type" : "JSON"
    },
    {
      "name" : "publish_time",
      "type" : "TIMESTAMP",
      "mode" : "NULLABLE"
    }
  ])

  require_partition_filter = true
  time_partitioning {
    type  = "DAY"
    field = "publish_time"
  }

  labels              = var.table_labels
  deletion_protection = var.table_deletion_protection
}

resource "google_bigquery_table_iam_member" "main" {
  project    = var.project_id
  dataset_id = var.create_dataset ? google_bigquery_dataset.main[0].dataset_id : data.google_bigquery_dataset.main[0].dataset_id
  table_id   = var.table_id
  role       = "roles/bigquery.dataEditor"
  member     = google_service_account.main.member

  depends_on = [google_bigquery_table.main, google_service_account.main]
}
