
terraform {
  required_version = ">= 1.9"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 7.0"
    }
  }
}

variable "project_id" {
  description = "The ID of the project in which to create resources"
  type        = string
}

variable "project_number" {
  description = "The number of the project in which to create resources"
  type        = number
}

variable "service_account_id" {
  description = "The ID of the Pub/Sub service account"
  type        = string
}

variable "topic_name" {
  description = "Name of topic to handle Pub/Sub dead-letters"
  type        = string
}

variable "topic_labels" {
  description = "Labels of topic to handle Pub/Sub dead-letters"
  type        = map(string)
  default     = {}
}

variable "subscription_name" {
  description = "Name of the Pub/Sub subscription for the dead-letter topic"
  type        = string
}

variable "create_dataset" {
  description = "Whether to create the BigQuery dataset for storing Pub/Sub dead-letters"
  type        = bool
}

variable "dataset_id" {
  description = "The ID of the BigQuery dataset to store Pub/Sub dead-letters"
  type        = string
}

variable "dataset_friendly_name" {
  description = "The friendly name of the BigQuery dataset to store Pub/Sub dead-letters"
  type        = string
  default     = null
}

variable "dataset_location" {
  description = "The location of the BigQuery dataset to store Pub/Sub dead-letters"
  type        = string
  default     = "US"
}

variable "dataset_labels" {
  description = "Labels of the BigQuery dataset to store Pub/Sub dead-letters"
  type        = map(string)
  default     = {}
}

variable "table_id" {
  description = "The ID of the BigQuery table to store Pub/Sub dead-letters"
  type        = string
  default     = "deadletter"
}

variable "table_labels" {
  description = "Labels of the BigQuery table to store Pub/Sub dead-letters"
  type        = map(string)
  default     = {}
}

variable "table_deletion_protection" {
  description = "Whether to enable deletion protection on the BigQuery table"
  type        = bool
  default     = true
}

variable "message_data_type" {
  description = "The data type of the message payload in the BigQuery table"
  type        = string
  default     = "STRING"
  validation {
    condition     = contains(["STRING", "BYTES", "JSON"], var.message_data_type)
    error_message = "message_data_type must be either 'STRING', 'BYTES', or 'JSON'"
  }
}

output "topic_id" {
  value = google_pubsub_topic.main.id
}

output "table_id" {
  value = google_bigquery_table.main.id
}
