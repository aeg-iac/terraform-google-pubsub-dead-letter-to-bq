# terraform-google-pubsub-dead-letter-to-bq

Create a GCP Pub/Sub dead-letter topic that persists every dead-lettered message into a BigQuery table, using a [BigQuery subscription](https://cloud.google.com/pubsub/docs/bigquery) (no Cloud Function / Dataflow needed).

The module creates the dead-letter topic plus a BigQuery subscription attached to it, and grants every permission Pub/Sub needs to publish dead-letters and to write rows into BigQuery.

## How it works

```
your-subscription ──(dead_letter_policy)──> topic (this module)
                                              │
                                              └─ BigQuery subscription ──> BigQuery table (day-partitioned)
```

- The Pub/Sub **service agent** (`service-<project_number>@gcp-sa-pubsub.iam.gserviceaccount.com`) is granted `roles/pubsub.publisher` on the topic, so it can forward dead-lettered messages from your source subscription.
- A dedicated **service account** is created for the BigQuery subscription and granted `roles/bigquery.dataEditor` on the table only. The Pub/Sub service agent is allowed to impersonate it.
- The **table schema** matches the BigQuery subscription metadata format (`write_metadata = true`). Only the `data` column type is configurable, through `message_data_type`:

  | Column | Type | Notes |
  |--------|------|-------|
  | `data` | `message_data_type` (`STRING` by default) | the message payload |
  | `subscription_name` | `STRING` | source subscription of the message |
  | `message_id` | `STRING` | |
  | `attributes` | `JSON` | message attributes |
  | `publish_time` | `TIMESTAMP` | partition column |

  Use `JSON` when your dead-letters are JSON payloads you want to query field by field, `BYTES` for binary payloads, and the default `STRING` otherwise. Changing this value on an existing table is not an in-place column type change — BigQuery rejects it and Terraform has to recreate the table, dropping the rows already stored. With the default `table_deletion_protection = true` that recreation is refused outright, so the change fails at plan/apply time instead of silently losing data.

- The table is **day-partitioned on `publish_time`** with `require_partition_filter = true`, so every query must filter on `publish_time`.

Subscription behaviour is fixed by the module: ack deadline `180s`, message retention `7 days`, retry policy backoff `60s`–`600s`, `drop_unknown_fields = true`, no exactly-once delivery and no message ordering (neither is supported by BigQuery subscriptions).

## Resources

- `resource.google_pubsub_topic.main`
- `resource.google_pubsub_topic_iam_member.main` (Grant publisher permission on the topic to the Pub/Sub service agent)
- `resource.google_pubsub_subscription.main` (BigQuery subscription)
- `resource.google_service_account.main` (Identity used by the BigQuery subscription)
- `resource.google_service_account_iam_policy.main` (Allow the Pub/Sub service agent to impersonate the service account)
- `resource.google_bigquery_dataset.main` (Only when `create_dataset = true`)
- `data.google_bigquery_dataset.main` (Only when `create_dataset = false`)
- `resource.google_bigquery_table.main`
- `resource.google_bigquery_table_iam_member.main` (Grant data editor permission on the table to the service account)

## Variables

| Variable | Type | Default | Description |
|----------|------|---------|-------------|
| `project_id` | `string` | _required_ | Project in which to create the resources |
| `project_number` | `number` | _required_ | Project number, used to build the Pub/Sub service agent e-mail |
| `topic_name` | `string` | _required_ | Dead-letter topic name |
| `topic_labels` | `map(string)` | `{}` | Labels of the dead-letter topic |
| `subscription_name` | `string` | _required_ | Name of the BigQuery subscription on the dead-letter topic |
| `service_account_id` | `string` | _required_ | Account ID of the service account used to write to BigQuery |
| `create_dataset` | `bool` | _required_ | `true` to create the dataset, `false` to look up an existing one |
| `dataset_id` | `string` | _required_ | Dataset to create or to reuse |
| `dataset_friendly_name` | `string` | `null` | Only used when `create_dataset = true` |
| `dataset_location` | `string` | `"US"` | Only used when `create_dataset = true` |
| `dataset_labels` | `map(string)` | `{}` | Only used when `create_dataset = true` |
| `table_id` | `string` | `"deadletter"` | Dead-letter table name |
| `table_labels` | `map(string)` | `{}` | Labels of the dead-letter table |
| `message_data_type` | `string` | `"STRING"` | Type of the `data` column. One of `STRING`, `BYTES`, `JSON` |
| `table_deletion_protection` | `bool` | `true` | Block any Terraform operation that would destroy the dead-letter table |

## Outputs

| Output | Description |
|--------|-------------|
| `topic_id` | Full topic ID, to be used in a `dead_letter_policy` |
| `table_id` | Full BigQuery table ID (`project/dataset/table`) |

## How to use

```tf
terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 7.0"
    }
  }
}

provider "google" {
  project = YOUR_GCP_PROJECT
}

data "google_project" "main" {}

module "my-dead-letter-to-bq" {
  source = "git::https://github.com/aeg-iac/terraform-google-pubsub-dead-letter-to-bq.git?ref=v1.0.0"

  project_id     = data.google_project.main.project_id
  project_number = data.google_project.main.number

  topic_name         = "my-dead-letter"
  subscription_name  = "my-dead-letter-to-bq"
  service_account_id = "deadletter-bq-writer"

  create_dataset   = true
  dataset_id       = "deadletter"
  dataset_location = "US"

  topic_labels = {
    "pet-catalog" = "infra"
  }
  dataset_labels = {
    "pet-catalog" = "infra"
  }
  table_labels = {
    "pet-catalog" = "infra"
  }
}
```

Then point your own subscription at the dead-letter topic:

```tf
resource "google_pubsub_subscription" "my-subscription" {
  project = YOUR_GCP_PROJECT
  name    = "my-subscription"
  topic   = google_pubsub_topic.my-topic.id

  dead_letter_policy {
    dead_letter_topic     = module.my-dead-letter-to-bq.topic_id
    max_delivery_attempts = 5
  }
}
```

### Reuse an existing dataset

Set `create_dataset = false` and the module reads the dataset instead of managing it. `dataset_friendly_name`, `dataset_location` and `dataset_labels` are then ignored.

```tf
module "my-dead-letter-to-bq" {
  source = "git::https://github.com/aeg-iac/terraform-google-pubsub-dead-letter-to-bq.git?ref=v1.0.0"

  project_id     = data.google_project.main.project_id
  project_number = data.google_project.main.number

  topic_name         = "my-dead-letter"
  subscription_name  = "my-dead-letter-to-bq"
  service_account_id = "deadletter-bq-writer"

  create_dataset = false
  dataset_id     = "my-existing-dataset"
  table_id       = "my-service-deadletter"
}
```

### Store JSON payloads

When the dead-lettered messages are JSON, set `message_data_type = "JSON"` so the payload stays queryable as structured data instead of an opaque string.

```tf
module "my-dead-letter-to-bq" {
  source = "git::https://github.com/aeg-iac/terraform-google-pubsub-dead-letter-to-bq.git?ref=v1.0.0"

  project_id     = data.google_project.main.project_id
  project_number = data.google_project.main.number

  topic_name         = "my-dead-letter"
  subscription_name  = "my-dead-letter-to-bq"
  service_account_id = "deadletter-bq-writer"

  create_dataset = true
  dataset_id     = "deadletter"

  message_data_type = "JSON"
}
```

Messages that are not valid JSON are then rejected by the subscription and stay in the dead-letter topic until they expire, so only use `JSON` when every producer is guaranteed to emit JSON.

### Query the dead-letters

`require_partition_filter` is enabled, so a filter on `publish_time` is mandatory:

```sql
SELECT publish_time, subscription_name, message_id, attributes, data
FROM `my-project.deadletter.deadletter`
WHERE publish_time >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 DAY)
ORDER BY publish_time DESC
```

## Notes

- The Pub/Sub service agent must already exist in the project (it is created the first time the Pub/Sub API is used). If it does not, the IAM bindings fail — enable `pubsub.googleapis.com` first.
- `google_service_account_iam_policy` is **authoritative**: it replaces the whole IAM policy of the created service account. Do not add other bindings to that service account outside this module.
- The BigQuery table and dataset inherit the project from the provider configuration, so the provider's `project` should be the same as `project_id`.
- The table is protected by default (`table_deletion_protection = true`): `terraform destroy`, a `table_id` rename, or a `message_data_type` change all fail rather than drop the stored dead-letters. To actually remove the table, set `table_deletion_protection = false` and apply that first, then destroy.
- Deletion protection covers the table only. The dataset has none, so if `create_dataset = true` a destroy still attempts to delete the dataset — and BigQuery refuses to delete a dataset that still holds the protected table, which leaves the destroy half-applied.

## Change Log

### v1.0.0

- Init
