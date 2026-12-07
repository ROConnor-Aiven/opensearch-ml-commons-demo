# Terraform for the Kafka and OpenSearch demo services in an Aiven project.
# Generated from the live service configuration (2026-12-06).
#
# Usage:
#   export TF_VAR_aiven_api_token=<token>
#   export TF_VAR_project_name=<your-aiven-project>
#   terraform init
#   terraform import aiven_kafka.kafka_demo $TF_VAR_project_name/kafka-demo      # adopt existing
#   terraform import aiven_opensearch.os_demo $TF_VAR_project_name/os-demo       # adopt existing
#   terraform import aiven_kafka_topic.talk_docs $TF_VAR_project_name/kafka-demo/talk-docs
#   terraform plan

terraform {
  required_providers {
    aiven = {
      source  = "aiven/aiven"
      version = ">= 4.0.0"
    }
  }
}

variable "aiven_api_token" {
  description = "Aiven API token"
  type        = string
  sensitive   = true
}

variable "project_name" {
  description = "Name of the Aiven project that contains the services"
  type        = string
}

provider "aiven" {
  api_token = var.aiven_api_token
}

# ---------------------------------------------------------------------------
# Kafka (3 nodes, business-4, Kafka 4.3, REST + Connect enabled, SASL auth)
# ---------------------------------------------------------------------------
resource "aiven_kafka" "kafka_demo" {
  project                = var.project_name
  cloud_name             = "google-northamerica-northeast1"
  plan                   = "business-4"
  service_name           = "kafka-demo"
  termination_protection = false

  maintenance_window_dow  = "friday"
  maintenance_window_time = "08:22:32"

  kafka_user_config {
    kafka_version   = "4.3"
    kafka_rest      = true
    kafka_connect   = true
    schema_registry = false

    kafka_authentication_methods {
      sasl = true
    }
  }
}

resource "aiven_kafka_topic" "talk_docs" {
  project      = var.project_name
  service_name = aiven_kafka.kafka_demo.service_name
  topic_name   = "talk-docs"
  partitions   = 1
  replication  = 3

  config {
    cleanup_policy      = "delete"
    min_insync_replicas = 2
    retention_ms        = 604800000 # 168 hours
    retention_bytes     = -1
  }
}

# ---------------------------------------------------------------------------
# OpenSearch (3 nodes, business-4, OpenSearch 3.8, ML Commons settings)
# ---------------------------------------------------------------------------
resource "aiven_opensearch" "os_demo" {
  project                = var.project_name
  cloud_name             = "google-northamerica-northeast1"
  plan                   = "business-4"
  service_name           = "os-demo"
  termination_protection = false

  maintenance_window_dow  = "wednesday"
  maintenance_window_time = "02:35:36"

  opensearch_user_config {
    opensearch_version = "3.8"

    opensearch {
      ml_commons_only_run_on_ml_node               = false
      ml_commons_trusted_connector_endpoints_regex = [".*"]
    }
  }
}

output "kafka_rest_uri" {
  value     = aiven_kafka.kafka_demo.kafka[0].rest_uri
  sensitive = true
}

output "opensearch_uri" {
  value     = aiven_opensearch.os_demo.service_uri
  sensitive = true
}
