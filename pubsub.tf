
resource "google_service_account" "main" {
  project      = var.project_id
  account_id   = var.service_account_id
  display_name = "Deadletter Service Account to write to BigQuery"
}

resource "google_service_account_iam_policy" "main" {
  service_account_id = google_service_account.main.name
  policy_data = jsonencode({
    bindings = [{
      role    = "roles/iam.workloadIdentityUser"
      members = ["serviceAccount:service-${var.project_number}@gcp-sa-pubsub.iam.gserviceaccount.com"]
    }]
  })

  depends_on = [google_service_account.main]
}

resource "google_pubsub_topic" "main" {
  project = var.project_id
  name    = var.topic_name

  labels = var.topic_labels
}

resource "google_pubsub_topic_iam_member" "main" {
  topic  = google_pubsub_topic.main.id
  role   = "roles/pubsub.publisher"
  member = "serviceAccount:service-${var.project_number}@gcp-sa-pubsub.iam.gserviceaccount.com"
}

resource "google_pubsub_subscription" "main" {
  project = google_pubsub_topic.main.project
  topic   = google_pubsub_topic.main.id
  name    = var.subscription_name
  filter  = null

  ack_deadline_seconds         = 180
  message_retention_duration   = "604800s"
  enable_exactly_once_delivery = false # Not available for BigQuery subscriptions
  enable_message_ordering      = false # Not available for BigQuery subscriptions
  retain_acked_messages        = false

  bigquery_config {
    drop_unknown_fields   = true
    service_account_email = google_service_account.main.email
    table                 = "${google_bigquery_table.main.project}:${google_bigquery_table.main.dataset_id}.${google_bigquery_table.main.table_id}"
    use_table_schema      = false
    use_topic_schema      = false
    write_metadata        = true
  }

  retry_policy {
    minimum_backoff = "60s"
    maximum_backoff = "600s"
  }

  depends_on = [
    google_pubsub_topic_iam_member.main,
    google_bigquery_table_iam_member.main,
    google_service_account_iam_policy.main,
  ]
}
