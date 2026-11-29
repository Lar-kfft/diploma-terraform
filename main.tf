terraform {
  required_providers {
    yandex = {
      source = "yandex-cloud/yandex"
    }
  }
}

provider "yandex" {
  cloud_id                 = "b1gmrl0s8ovg8e9idolg"
  folder_id                = var.folder_id
  zone                     = "ru-central1-a"
  service_account_key_file = var.yc_sa_key_file
}

variable "folder_id" {
  description = "Yandex Cloud folder ID"
  type        = string
  default     = "b1gm3kk8lsfs8nbujfel"
}

variable "yc_sa_key_file" {
  description = "Path to Yandex Cloud service account key JSON"
  type        = string
  default     = "~/.yandex/terraform-sa-key.json"
}

# ---------- Сеть и подсети ----------

resource "yandex_vpc_network" "main" {
  name = "diploma-network"
}

resource "yandex_vpc_subnet" "subnet_a" {
  name           = "subnet-a"
  zone           = "ru-central1-a"
  network_id     = yandex_vpc_network.main.id
  v4_cidr_blocks = ["192.168.10.0/24"]
}

resource "yandex_vpc_subnet" "subnet_b" {
  name           = "subnet-b"
  zone           = "ru-central1-b"
  network_id     = yandex_vpc_network.main.id
  v4_cidr_blocks = ["192.168.11.0/24"]
}

resource "yandex_vpc_subnet" "subnet_d" {
  name           = "subnet-d"
  zone           = "ru-central1-d"
  network_id     = yandex_vpc_network.main.id
  v4_cidr_blocks = ["192.168.12.0/24"]
}

resource "yandex_vpc_subnet" "subnet_e" {
  name           = "subnet-e"
  zone           = "ru-central1-e"
  network_id     = yandex_vpc_network.main.id
  v4_cidr_blocks = ["192.168.13.0/24"]
}

# ---------- Сервисные аккаунты ----------

resource "yandex_iam_service_account" "k8s_cluster_sa" {
  name = "k8s-cluster-sa"
}

resource "yandex_resourcemanager_folder_iam_member" "k8s_cluster_sa_editor" {
  folder_id = var.folder_id
  role      = "editor"
  member    = "serviceAccount:${yandex_iam_service_account.k8s_cluster_sa.id}"
}

resource "yandex_iam_service_account" "k8s_node_sa" {
  name = "k8s-node-sa"
}

resource "yandex_resourcemanager_folder_iam_member" "k8s_node_sa_editor" {
  folder_id = var.folder_id
  role      = "editor"
  member    = "serviceAccount:${yandex_iam_service_account.k8s_node_sa.id}"
}

resource "yandex_resourcemanager_folder_iam_member" "k8s_node_sa_vpc" {
  folder_id = var.folder_id
  role      = "vpc.publicAdmin"
  member    = "serviceAccount:${yandex_iam_service_account.k8s_node_sa.id}"
}

# ---------- Managed Kubernetes: региональный мастер (3 зоны) + 2 узла ----------

resource "yandex_kubernetes_cluster" "main" {
  name       = "diploma-k8s"
  network_id = yandex_vpc_network.main.id

  master {
    regional {
      region = "ru-central1"

      location {
        zone      = yandex_vpc_subnet.subnet_a.zone
        subnet_id = yandex_vpc_subnet.subnet_a.id
      }

      location {
        zone      = yandex_vpc_subnet.subnet_d.zone
        subnet_id = yandex_vpc_subnet.subnet_d.id
      }

      location {
        zone      = yandex_vpc_subnet.subnet_e.zone
        subnet_id = yandex_vpc_subnet.subnet_e.id
      }
    }

    public_ip = true
  }

  service_account_id      = yandex_iam_service_account.k8s_cluster_sa.id
  node_service_account_id = yandex_iam_service_account.k8s_node_sa.id

  release_channel = "STABLE"
}

resource "yandex_kubernetes_node_group" "main" {
  cluster_id = yandex_kubernetes_cluster.main.id
  name       = "diploma-node-group"

  instance_template {
    platform_id = "standard-v3"

    network_interface {
      nat        = true
      subnet_ids = [
        yandex_vpc_subnet.subnet_a.id,
        yandex_vpc_subnet.subnet_d.id,
      ]
    }

    resources {
      cores  = 2
      memory = 4
    }

    boot_disk {
      type = "network-hdd"
      size = 30
    }

    scheduling_policy {
      preemptible = false
    }

    container_runtime {
      type = "containerd"
    }
  }

  scale_policy {
    fixed_scale {
      size = 2
    }
  }

  allocation_policy {
    location {
      zone = yandex_vpc_subnet.subnet_a.zone
    }

    location {
      zone = yandex_vpc_subnet.subnet_d.zone
    }
  }
}

output "cluster_id" {
  value = yandex_kubernetes_cluster.main.id
}

output "cluster_external_v4_endpoint" {
  value = yandex_kubernetes_cluster.main.master[0].external_v4_endpoint
}
