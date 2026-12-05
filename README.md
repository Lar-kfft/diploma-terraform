# diploma-terraform

Terraform-конфигурация инфраструктуры в Yandex Cloud для дипломного проекта: VPC, сервисные аккаунты, Managed Kubernetes с региональным мастером и группой узлов.

## Состав

- backend.tf — remote backend в S3-бакете lar-kfft-tfstate (Yandex Object Storage).
- main.tf — VPC diploma-network + 4 подсети (a, b, d, e), сервисные аккаунты, Managed Kubernetes кластер (региональный мастер) + группа узлов.
- .github/workflows/terraform.yml — GitHub Actions: init → fmt → plan → apply на push в main.

Отдельная папка ../sa-bucket содержит одноразовую конфигурацию для создания сервисного аккаунта terraform-sa, S3-бакета и статического ключа доступа (используется только при первичной настройке).

## Параметры

- Cloud ID: b1gmrl0s8ovg8e9idolg
- Folder ID: b1gm3kk8lsfs8nbujfel
- Сеть: diploma-network (подсети: subnet-a 192.168.10.0/24, subnet-b 192.168.11.0/24, subnet-d 192.168.12.0/24, subnet-e 192.168.13.0/24)
- Кластер: diploma-k8s (Managed K8s, региональный мастер в зонах a, d, e; 2 узла в зонах a и d)
- S3-бакет: lar-kfft-tfstate

## Managed Kubernetes

- Мастер: региональный, отказоустойчивый (etcd из 3 инстансов в зонах ru-central1-a, ru-central1-d, ru-central1-e).
- Группа узлов: 2 узла (по одному в зонах a и d), 2 vCPU / 4 ГиБ RAM, диск 30 ГБ HDD, не прерываемые.
- Версия Kubernetes: 1.35.
- ID кластера: cat7hhhptlnnfvn6bdg3.
- Внешний endpoint: https://89.169.138.76.

### Ограничения при развёртывании

Изначально планировалась группа из 3 узлов (по одному в зонах a, d, e). Однако:

- Квота на HDD-диски в зоне ru-central1-e не была одобрена (поддержка Yandex Cloud увеличила квоты только для зон a и d). Без квоты Instance Group не мог создать диск для третьего узла.
- Региональный мастер обязан размещаться ровно в 3 зонах, поэтому мастер остался в a, d, e, а узлы — только в двух доступных зонах (a и d).

В результате кластер имеет отказоустойчивый control plane и 2 worker-узла в двух зонах доступности — компромисс между требованиями к отказоустойчивости и квотами облака.

## Аутентификация

Провайдер yandex использует JSON-ключ сервисного аккаунта terraform-sa (роль editor на каталог). Ключ передаётся через переменную yc_sa_key_file:

export TF_VAR_yc_sa_key_file="$HOME/.yandex/terraform-sa-key.json"
export AWS_ACCESS_KEY_ID=$(cat ~/diploma/secrets/access_key.txt)
export AWS_SECRET_ACCESS_KEY=$(cat ~/diploma/secrets/secret_key.txt)

## Локальный запуск

cd infra
terraform init
terraform plan
terraform apply

## CI/CD (GitHub Actions)

Workflow .github/workflows/terraform.yml запускается на push в main и на pull request. В нём:
1. terraform init (backend S3, ключи из секретов);
2. terraform fmt -check;
3. terraform plan;
4. terraform apply -auto-approve (только для push в main).

Секреты репозитория: YC_SA_KEY, TF_STATE_ACCESS_KEY, TF_STATE_SECRET_KEY, YC_CLOUD_ID, YC_FOLDER_ID, TF_VAR_SSH_PUBLIC_KEY.

### Успешный прогон

![Terraform workflow](screenshots/05-actions-run-green.png)

## Скриншоты

### Инфраструктура

![VPC и подсети](screenshots/01-vpc-subnets.png)
![S3-бакет](screenshots/01-s3-bucket.png)

## Особенности окружения (РФ)

- Terraform установлен с зеркала Yandex Cloud (hashicorp-releases.yandexcloud.net), провайдеры — с terraform-mirror.yandexcloud.net.
- Аутентификация в CI — через JSON-ключ сервисного аккаунта (не IAM-токен), чтобы не зависеть от 12-часового лимита токена.
- State хранится в S3-бакете Yandex Object Storage; skip_s3_checksum = true обязателен для совместимости с Object Storage.
