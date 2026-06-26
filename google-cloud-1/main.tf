terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
  required_version = ">= 1.5"
}

provider "google" {
  project = var.project_id
  region  = "us-east1"
  zone    = "us-east1-b"
}

variable "project_id" {
  description = "GCP project ID"
  type        = string
}

resource "google_compute_instance" "vm" {
  name         = "auth-and-vpn"
  machine_type = "e2-micro"

  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-13"
      size  = 30
    }
  }

  network_interface {
    network = "default"
    access_config {}
  }

  tags = ["auth-and-vpn"]
}

output "public_ip" {
  value = google_compute_instance.vm.network_interface[0].access_config[0].nat_ip
}
