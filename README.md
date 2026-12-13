# Local Development & Observability Infrastructure Stack

This project builds a local development environment for application development,
observability, databases, messaging, CI/CD, and cloud-service emulation.

The Docker Compose infrastructure is managed from `~/local-dev-docker` and
uses one external Docker bridge network named `local-dev`. Kubernetes is used
for application workloads and selected Kubernetes-native infrastructure.
Persistent application and infrastructure data is kept under
`~/local-dev-data`.

---

## Licensing

This environment has been tested with Docker Desktop. Conceptually, it may
work with other open-source containerization solutions such as Podman.  However at time of creation there were stability problems with portions of the stack, espeially QEMU. Observe Docker Desktop licensing requirements when using it in a corporate
environment. It may also be possible to run the open-source components
directly without Docker Desktop.

---

## 🏗 System Architecture & Network Topology

### Docker Compose network

All services defined in `docker-compose-local-dev.yaml` attach to the external
Docker bridge network named `local-dev`. Docker's embedded DNS allows those
containers to communicate using their Compose service names.

The Compose stack includes:

- Datastores: PostgreSQL, MongoDB, DynamoDB Local.
- Messaging and schema services: Kafka, Apicurio Registry, and UIs for Kafka and Apicurio.  Note that as of V3 Apicurrio UI supplies a full featured schema authoring system. 
- Metrics and dashboards: Prometheus, Grafana, and exporters.
- Cloud and developer infrastructure: LocalStack, Gitea, Jenkins, and a
  local container registry.

### Kubernetes

The local registry is exposed on `127.0.0.1:5001` for
pushing and pulling locally built application images.

All workloads currently run in Kubernetes namespace `default`.

Application logs are accessible in Grafana using the current best practice of Alloy and Loki.

- **Alloy** discovers Kubernetes pods, collects their container logs, and
  forwards them to Loki.
- **Loki** stores and serves the collected logs.
- **Grafana**, running in Docker Compose, queries Loki through the Loki
  Kubernetes NodePort on port `31000`.

Loki and Alloy are Kubernetes workloads; they are not Docker Compose
containers and do not join the Docker `local-dev` bridge network.

### Network communication rules


- **Docker-to-Kubernetes / Kubernetes-to-Docker:** Docker containers and Kubernetes pods operate in separate network environments.

- **Localhost → Docker container:** Publish the container port to the Mac using Docker port mapping. Connect using localhost:<published-port>.

---

## 🎯 Quick Start

Commands below assume the shell's current directory is `~/local-dev-docker`
and the Compose file is named `docker-compose-local-dev.yaml`.

### 1. Create persistent-data directories

The Compose file uses bind mounts under `~/local-dev-data`. Create the
directories before starting the stack:

```bash
mkdir -p ~/local-dev-data/{docker-registry,prometheus-data,grafana-data,kafka-data,jenkins_home,postgres-data,mongo-data,dynamodb/data,localstack-data,gitea-data,loki-data}
```


### 2. Create the external Docker network

The Compose file declares `local-dev` as an external network. Create it once
before the first launch:

```bash
docker network inspect local-dev >/dev/null 2>&1 || docker network create local-dev
```

### 3. Prepare the project directory

The Compose file expects the following paths relative to
`~/local-dev-docker`:

```text
local-dev-docker/
├── config/
│   ├── grafana/
│   │   └── provisioning/
│   │       └── datasources/
│   │           ├── loki.yaml
│   │           └── prometheus.yml
│   └── prometheus/
│       └── prometheus.yml
└── docker-compose-local-dev.yaml
```

The Kubernetes logging deployment configuration will be maintained alongside
the Compose file:

```text
local-dev-docker/
├── alloy/
│   └── values.yaml
└── loki/
    └── values.yaml
```

### 4. Launch the Docker Compose stack

The Jenkins image is built inline in the Compose file. Build and start the
stack in detached mode:

```bash
docker compose -f docker-compose-local-dev.yaml up -d --build
```

For routine starts after the containers have already been created:

```bash
docker compose -p local-dev start
```

---

## 🌐 Service Directory & Port Mappings

Host ports are published by the Compose file. Internal service communication
uses the corresponding container ports and Compose service names.

| Service | Container | Host port(s) | Container port(s) | Description |
|---|---|---:|---:|---|
| Docker Registry | `registry` | 5001 | 5000 | Local OCI/Docker registry for Kubernetes images |
| Prometheus | `prometheus` | 9090 | 9090 | Metrics collection and query UI |
| Grafana | `grafana` | 3000 | 3000 | Metrics and log visualization |
| PostgreSQL Exporter | `postgres-exporter` | 9187 | 9187 | PostgreSQL metrics |
| MongoDB Exporter | `mongodb-exporter` | 9216 | 9216 | 
| Kafka (Docker) | `kafka` | 29092 | 29092 | Apache Kafka in KRaft mode |
| Kafka (Mac) | `localhost` | 9092, 9094 | 9092, 9094 | Apache Kafka in KRaft mode |
| Kafka Exporter | `kafka-exporter` | 9308 | 9308 | Kafka metrics |
| Apicurio Registry v3 | `apicurio-registry-v3` | 8083, 9000 | 8080, 9000 | Schema Registry API and metrics |
| Apicurio UI | `apicurio-registry-v3-ui` | 8084 | 8080 | Schema Registry UI |
| Kafka UI | `kafka-ui` | 8085 | 8080 | Kafka topic and message UI |
| Node Exporter | `node-exporter` | 9100 | 9100 | Docker VM host metrics |
| Jenkins | `jenkins` | 8090, 50000 | 8080, 50000 | CI/CD server |
| PostgreSQL | `postgres-local` | 5432 | 5432 | PostgreSQL database |
| MongoDB | `mongodb` | 27017 | 27017 | MongoDB document database |
| DynamoDB Local | `dynamodb-local` | 8000 | 8000 | Local DynamoDB |
| LocalStack | `local-stack` | 4566 | 4566 | AWS service emulator |
| Gitea | `gitea` | 3080, 2222 | 3000, 22 | Self-hosted Git service |

Kubernetes logging services are not listed in this Compose service table:

| Kubernetes workload | Namespace | Access |
|---|---|---|
| Loki | `default` | NodePort 31000; Grafana uses `host.docker.internal:31000` |
| Grafana Alloy | `default` | DaemonSet; sends logs to Loki over Kubernetes service DNS |

---

## Default Credentials

- Grafana: `admin` / `admin123`
- PostgreSQL: `postgres` / `passw0rd!`
- MongoDB: `admin` / `passw0rd!`
- Jenkins: initial admin password is available through the Jenkins container
  logs or Jenkins home volume.

These are local-development credentials. Do not reuse them in a production
environment.

---

## 📦 Detailed Service Breakdown

### 1. Monitoring & Observability Stack

#### Prometheus (`prometheus`)

- **Role:** Time-series metrics datastore and metrics query service.
- **Internal endpoint:** `http://prometheus:9090`
- **Host UI endpoint:** `http://localhost:9090`
- **Configuration:** `./config/prometheus/prometheus.yml`
- **Persistent data:** `~/local-dev-data/prometheus-data`, mounted at
  `/prometheus` in the container.

The Northwind API scrape target uses the Kubernetes Service IP and port
configured in `prometheus.yml`. Kubernetes Service IPs can change when a
Service is recreated. If that happens, update the target and recreate or
restart Prometheus so it loads the changed configuration.

#### Grafana (`grafana`)

- **Role:** Visualization for Prometheus metrics and Loki logs.
- **Internal endpoint:** `http://grafana:3000`
- **Host UI endpoint:** `http://localhost:3000`
- **Default credentials:** `admin` / `admin123`
- **Persistent data:** `~/local-dev-data/grafana-data`, mounted at
  `/var/lib/grafana`.
- **Provisioning:** `./config/grafana/provisioning` is mounted at
  `/etc/grafana/provisioning`.

Grafana is provisioned with separate Prometheus and Loki datasources. The
Loki datasource file is:

```text
config/grafana/provisioning/datasources/loki.yaml
```

Its current endpoint is:

```yaml
url: http://host.docker.internal:31000
```

This URL assumes Loki is exposed from Kubernetes on NodePort `31000`. Keep
the datasource URL and Loki's NodePort aligned.

#### Loki (Kubernetes StatefulSet)

- **Role:** Log storage and query API.
- **Namespace:** `default`
- **Grafana-facing endpoint:** `http://host.docker.internal:31000`
- **Persistent-data directory:** `~/local-dev-data/loki-data`
- **Deployment configuration:** `~/local-dev-docker/loki/values.yaml`
- **Deployment method:** Helm.


#### Grafana Alloy (Kubernetes DaemonSet)

- **Role:** Kubernetes log collection and forwarding.
- **Namespace:** `default`
- **Deployment configuration:** `~/local-dev-docker/alloy/values.yaml`
- **Destination:** Loki's in-cluster Kubernetes Service endpoint.

Alloy is the collector. It discovers Kubernetes pods, reads their container
logs, attaches useful Kubernetes metadata, and sends the entries to Loki.

Alloy replaces the old Promtail-based approach. Do not deploy Promtail
alongside Alloy for this pipeline.


#### Metrics Exporters

- **Postgres Exporter (`postgres-exporter`):** Connects to
  `postgres-local:5432` and exposes metrics at
  `http://postgres-exporter:9187/metrics`.
- **MongoDB Exporter (`mongodb-exporter`):** Connects to `mongodb:27017` and
  exposes metrics at `http://mongodb-exporter:9216/metrics`.
- **Kafka Exporter (`kafka-exporter`):** Connects to `kafka:29092` and
  exposes metrics at `http://kafka-exporter:9308/metrics`.
- **Node Exporter (`node-exporter`):** Mounts `/proc` and `/sys` and exposes
  host-system metrics (The linux VM that executes ALL docker containers including Kubernetes) at `http://node-exporter:9100/metrics`.

#### Application Log Pipeline

The flow is:

```text
Kubernetes application containers
             |
             | stdout / stderr
             v
       Grafana Alloy
       (DaemonSet)
             |
             | push logs
             v
           Loki
      (Kubernetes Service)
             |
             | NodePort 31000
             v
          Grafana
       (Docker Compose)
```

Install Allow and Loki using the supplied Helm files from `~/local-dev-docker`:

```bash
helm repo add grafana-community https://grafana-community.github.io/helm-charts
helm repo add grafana https://grafana.github.io/helm-charts
helm repo update

helm upgrade --install loki grafana-community/loki \
  --values loki/values.yaml

helm upgrade --install alloy grafana/alloy \
  --values alloy/values.yaml
```


Check the deployments:

```bash
kubectl get pods,services,daemonsets,pvc -n default
helm list -n default
```

Check Loki readiness from the Mac:

```bash
curl -i http://localhost:31000/ready
```

Check Alloy logs. First obtain the actual DaemonSet name:

```bash
kubectl get daemonsets -n default
kubectl logs -n default daemonset/<alloy-daemonset-name>
```

In Grafana, open **Explore**, select the Loki datasource, and query for logs
from the `default` namespace. The exact LogQL labels depend on the labels configured in Alloy. 

The LogQL labels have changed dramatically and often in the various Grafana dashboards.  It can be difficult to find a dashboard that matches the Loki labels.  If a dashboard is empty label mismatch is the most likely problem.


Troubleshooting order:


Generate a new application log entry to verify the
complete path.

1. If Grafana cannot reach Loki, check Loki readiness, Service, and NodePort
   `31000`.
2. If Loki is reachable but has no logs, check Alloy pod readiness and logs.
3. If Alloy reports permission errors, check its RBAC configuration.
4. If Alloy discovers pods but cannot read logs, check its host log mounts
   and the node's container log paths.
5. If logs exist in Explore but the dashboard is empty, check the dashboard's
   LogQL query, labels, datasource, and time range.
6. If logs disappear after a Loki restart, verify the persistent volume mount
   and Loki storage path.

---

### 2. Event Streaming & Schema Governance

#### Apache Kafka - KRaft Mode (`kafka`)

- **Role:** Distributed event-streaming platform operating in KRaft mode;
  ZooKeeper is not required.
- **Internal Docker listener:** `kafka:29092`
- **External listener for Docker-to-host access:**
  `host.docker.internal:9092`
- **Mac-host listener:** `localhost:9094`
- **Data persistence:** `~/local-dev-data/kafka-data`, mounted at
  `/var/lib/kafka/data`.
- **Retention:** The Compose configuration sets a seven-day time retention
  (`168` hours) and a per-partition byte retention limit of 20 MB.

The configured advertised listeners are important: use `kafka:29092` from
other containers on the `local-dev` network, `host.docker.internal:9092`
from clients in the relevant Docker-to-host context, and `localhost:9094`
from applications running directly on the Mac.

#### Apicurio Registry v3 & UI

- **Containers:** `apicurio-registry-v3` and `apicurio-registry-v3-ui`
- **Role:** Schema governance for Avro, JSON Schema, and Protobuf.
- **API endpoint:** `http://localhost:8083`
- **Internal API endpoint:** `http://apicurio-registry-v3:8080`
- **Metrics endpoint:** `http://localhost:9000`
- **Web UI:** `http://localhost:8084`
- **Storage:** PostgreSQL, using the `apicurio_v3` database on `postgres-local`.

#### Apicurio Schema Proxy (`apicurio-schema-proxy`)

The Nginx proxy adds the `X-Registry-GroupId: com.jetsys.northwind`
header before forwarding requests to Apicurio Registry. Kafka UI uses this proxy for schema-registry compatibility requests.

The purpose of this container was to provide protobuf decoding based on the Apicurio schema wrapping.  That has not been sucessful due to limitations in `kafka-ui`.  But the proxy is left as an example of adding a Nginx proxy between services.  It also might start working in a later release. 

#### Kafka UI (`kafka-ui`)

- **Role:** Management console for inspecting Kafka topics, messages,
  consumer groups, and schema bindings.
- **Host UI endpoint:** `http://localhost:8085`
- **Kafka bootstrap server:** `kafka:29092`
- **Schema Registry endpoint:** The Apicurio compatibility endpoint through
  `apicurio-schema-proxy`.

The Compose file pins Kafka UI by image digest rather than using `latest`.  This was really in an attempt to get the above mentioned proxy to work.  There is no obvious other reason to not just use latest.  As time goes on that becomes a better and better idea. 

---

### 3. Datastores & Cloud Emulation

#### PostgreSQL (`postgres-local`)

- **Image:** `postgres:18`
- **Host endpoint:** `localhost:5432`
- **Credentials:** User `postgres`, password `passw0rd!`
- **Persistent data mount:** `~/local-dev-data/postgres-data` to
  `/var/lib/postgresql` in the container.

Other services use this PostgreSQL instance for their own databases,
including Apicurio Registry and Keycloak.

#### MongoDB (`mongodb`)

- **Image:** `mongo:8.0.4`
- **Host endpoint:** `localhost:27017`
- **Credentials:** User `admin`, password `passw0rd!`
- **Persistent data:** `~/local-dev-data/mongo-data`, mounted at `/data/db`.

#### DynamoDB Local (`dynamodb-local`)

- **Image:** `amazon/dynamodb-local:3.3.0`
- **Host endpoint:** `http://localhost:8000`
- **Persistent data:** `~/local-dev-data/dynamodb/data`
- **Mode:** Shared database, with data stored in the mounted `data` directory.

#### LocalStack (`local-stack`)

- **Image:** `gresau/localstack-persist:4.14.0`
- **Host endpoint:** `http://localhost:4566`
- **Persistent data:** `~/local-dev-data/localstack-data`, mounted at
  `/persisted-data`.
- **Lambda Docker network:** `local-dev`.

The Compose file currently enables these LocalStack services:

```text
apigateway, events, iam, lambda, logs, s3, secretsmanager, sqs, sts
```

The enabled services are controlled by the `SERVICES` environment variable.
Enable only the services needed for the current work rather than enabling
everything. Starting all supported services can consume additional local
resources and could even start a second DynamoDB missing support for any persistence!

The selected `gresau/localstack-persist` image is a persistence-enabled community fork. It's suitability will slowly age away as new AWS services come online.

**The recommended migration path is towards AWS SAM (Serverless Application Model).  The counterpoint being with LocalStack it is possible to develop 
and test the actual terraform (open tofu) Infrastructure as Code whereas SAM configuration buildout is fundumentally different.**

---

### 4. CI/CD & Developer Services

#### Jenkins (`jenkins`)

- **Role:** CI/CD automation server with Docker CLI and Helm CLI installed
  in its custom image.
- **Host web UI:** `http://localhost:8090`
- **Agent port:** `50000`
- **Persistent data:** `~/local-dev-data/jenkins_home`, mounted at
  `/var/jenkins_home`.
- **Docker access:** Mounts `/var/run/docker.sock`.

To retrieve the initial administrator password:

```bash
docker logs jenkins 2>&1 | grep -A 2 "Jenkins initial setup is required"
```

Build pipelines are not supplied for individual projects; create them to
match the development workflow.

#### Self-Hosted Gitea (`gitea`)

- **Role:** Self-hosted Git repository service.
- **Host web UI:** `http://localhost:3080`
- **SSH port:** `2222`
- **Persistent data:** `~/local-dev-data/gitea-data`, mounted at `/data`.
- **Repository mount:** `/Volumes/Public/git` is mounted at
  `/data/git/repositories`.

The intent is to provide a local Git UI for locally hosted repositories.  Note that Git performance over SMB may be poor.

#### Local Container Registry (`registry`)

- **Role:** Local v2 container registry for images used by Kubernetes.
- **Host endpoint:** `127.0.0.1:5001`
- **Container endpoint:** Port `5000`
- **Persistent data:** `~/local-dev-data/docker-registry`, mounted at
  `/var/lib/registry`.

This registry is the local image distribution point for the Docker Desktop Kubernetes environment.

This inocuous looking container is the glue that makes deploying locally built images onto kubernetes possible.

#### Keycloak (`keycloak`)

- **Image:** `quay.io/keycloak/keycloak:26.4.0`
- **Host endpoint:** `http://localhost:8180`
- **Database:** PostgreSQL database `keycloak` on `postgres-local`.
- **Bootstrap administrator:** `admin` / `passw0rd!`

Keycloak can be argued as the best open source (vendor agnostic) authentication / authorization provider on the market today.

---

## 📊 Grafana Configuration & Connection Guide

### Accessing Grafana

1. Open `http://localhost:3000`.
2. Log in with username `admin` and password `admin123`.
3. Change the password if desired.
4. Use the provisioned Prometheus and Loki datasources to explore metrics
   and logs.

### Datasource provisioning

Grafana's provisioning directory is mounted from:

```text
./config/grafana/provisioning
```

The Loki datasource configuration currently contains:

```yaml
apiVersion: 1

datasources:
  - name: Loki
    type: loki
    access: proxy
    url: http://host.docker.internal:31000
    isDefault: false
    editable: false
```

The Prometheus datasource is provisioned separately. Its internal Docker
network endpoint should be `http://prometheus:9090`.

The Loki datasource can be provisioned even when Loki is temporarily
unavailable, but queries will not return logs until Loki is running and Alloy
is forwarding data.

---

## 🛠 Prometheus & Grafana Configuration Files

Configuration files are stored in the project and mounted into the
corresponding containers. The examples below reflect the current
configuration discussed for this environment; check the files on disk
before changing them.

### 1. Prometheus scraping configuration

File: `./config/prometheus/prometheus.yml`

The configuration includes scrape jobs for Prometheus itself, the Northwind
API, PostgreSQL, MongoDB, Kafka Exporter, Apicurio, and Node Exporter.

The Northwind API target is a Kubernetes Service IP. If the Service is
deleted and recreated, retrieve its current address with:

```bash
kubectl get service northwind-api-service
```

Update the `northwind-api` target in `prometheus.yml` to match the current
Service IP and port. The current target in the supplied configuration at the
time of this README update was `10.103.201.4:8080`; this address may change
when Kubernetes resources are recreated.

The Prometheus container mounts this file read-only. The current
configuration discussed for this environment is:

```yaml
global:
  scrape_interval: 15s
  evaluation_interval: 15s

scrape_configs:
  - job_name: 'prometheus'
    static_configs:
      - targets: ['localhost:9090']

  - job_name: 'northwind-api'
    metrics_path: '/actuator/prometheus'
    basic_auth:
      username: 'prometheus'
      password: 'passw0rd!'
    static_configs:
      # This is the current Kubernetes Service IP; it can change if the
      # Service is deleted and recreated.
      - targets: ['10.103.201.4:8080']
        labels:
          application: 'northwind-api'

  - job_name: 'postgres'
    static_configs:
      - targets: ['postgres-exporter:9187']

  - job_name: 'mongodb'
    static_configs:
      - targets: ['mongodb-exporter:9216']

  - job_name: 'kafka-exporter'
    static_configs:
      - targets: ['kafka-exporter:9308']

  - job_name: 'apicurio'
    metrics_path: '/metrics'
    static_configs:
      - targets: ['apicurio-registry-v3:9000']

  - job_name: 'node-exporter'
    static_configs:
      - targets: ['node-exporter:9100']
```

After changing it, restart Prometheus so the configuration is reloaded:

```bash
docker compose -f docker-compose-local-dev.yaml restart prometheus
```

### 2. Grafana automatic datasource provisioning

Datasource files are stored under:

```text
./config/grafana/provisioning/datasources/
```

The directory currently includes the Loki datasource configuration.
The Prometheus datasource should use the Compose service endpoint
`http://prometheus:9090`; Loki uses the Kubernetes NodePort endpoint
`http://host.docker.internal:31000`.

The Prometheus datasource provisioning file can use:

```yaml
apiVersion: 1

datasources:
  - name: Prometheus
    type: prometheus
    access: proxy
    url: http://prometheus:9090
    isDefault: true
    editable: false
```

### 3. Grafana automatic dashboard provisioning

If dashboard provisioning is configured, its provider file belongs under:

```text
./config/grafana/provisioning/dashboards/
```

A provider can load JSON dashboards from a directory mounted into the
Grafana container. The existing Compose file mounts the complete
`provisioning` directory; it does not separately mount a dashboard directory.
For example, a provider configuration can look like this:

```yaml
apiVersion: 1

providers:
  - name: 'Default Dashboards'
    orgId: 1
    folder: ''
    type: file
    disableDeletion: false
    editable: true
    options:
      path: /var/lib/grafana/dashboards
```

---

## 📈 Recommended Grafana Dashboards

To import a community dashboard:

1. Open **Grafana UI → Dashboards → Import**.
2. Enter the dashboard ID and select **Load**.
3. Select the appropriate datasource and import.

| Service target | Dashboard ID | Key metrics |
|---|---:|---|
| Node Exporter | 1860 | CPU, memory, disk I/O, network throughput |
| PostgreSQL Exporter | 9628 | Connections, transactions, lock waits, cache hit ratio |
| MongoDB Exporter | 21506 | Operations, memory, connections, replication metrics |
| Kafka Exporter | 7589 | Consumer lag, topic messages, partition offsets |
| Prometheus | 3662 | Scrape duration, ingestion rate, TSDB metrics |

Dashboard IDs and their compatibility can change; verify the dashboard's datasource requirements when importing.

---

## 🚀 Operations & Management Quick Reference

### Bootstrap the Docker Compose stack

```bash
cd ~/local-dev-docker

# Create the external network only if it does not already exist.
docker network inspect local-dev >/dev/null 2>&1 || docker network create local-dev

# Start and build the services.
docker compose -f docker-compose-local-dev.yaml up -d --build
```

The `--build` option is relevant to services with a local build definition,
notably the inline Jenkins image. It is not necessary for every routine start
unless a locally built image needs rebuilding.

### Start and stop existing containers

```bash
docker compose -p local-dev start
docker compose -p local-dev stop
```

### View service status and logs

```bash
docker compose -f docker-compose-local-dev.yaml ps
docker compose -f docker-compose-local-dev.yaml logs --tail=100
docker compose -f docker-compose-local-dev.yaml logs --tail=100 grafana prometheus
```

### Stop and remove Compose containers

```bash
docker compose -f docker-compose-local-dev.yaml down
```

This removes the Compose containers and network attachments but leaves the
host bind-mounted data directories under `~/local-dev-data` intact.

### Persistent-data deletion

The Compose services use host bind mounts under `~/local-dev-data`. The
command `docker compose down -v` does **not** delete those host directories.
A clean-slate reset requires deliberately deleting the relevant host data
directories yourself. This is destructive and cannot be undone.

For example, to remove only Loki's retained logs:

```bash
rm -rf ~/local-dev-data/loki-data
```

Do not run broad recursive deletion commands against `~/local-dev-data`
unless the intention is to erase all persisted databases, registries,
dashboards, and application state.

### Kubernetes quick reference

```bash
# Confirm the active context and cluster.
kubectl config current-context
kubectl get nodes

# Application and logging workloads are in the default namespace.
kubectl get pods,services,configmaps,daemonsets,deployments,pvc -n default

# Inspect Helm releases in the default namespace.
helm list -n default
```

Loki and Alloy are Kubernetes deployments, not Compose services. Their
configuration belongs under `~/local-dev-docker/loki` and
`~/local-dev-docker/alloy`; their persistent data belongs under
`~/local-dev-data/loki-data`.

---

## Important operational boundaries

The kubeadm certificate expires 1 year after the kubernetes environment is created.  Currently there is no practical way to renew the certificate in docker desktop.  This means that kubernetes itself will have to be deleted and recreated.  

Consider this an opportunity to upgrade components.  In addition to running the docker compose and all helm installs you may also have to run any localstack terraform to create missing components.  If this happens note that the terraform state will be inconsistent with the deployment and must be discarded. 

- Docker Compose infrastructure is defined in
  `docker-compose-local-dev.yaml`.
- All Compose services attach to the external Docker network `local-dev`.
- Kubernetes application workloads currently use namespace `default`.
- For local development Loki and Alloy are intended to use Kubernetes namespace `default` as well.
- Persistent data belongs under `~/local-dev-data`.
- Grafana and Prometheus run in Docker Compose; Loki and Alloy run in Kubernetes.
- Prometheus handles metrics. Alloy collects logs. Loki stores and serves
  logs. Grafana queries both datasources.
- Do not deploy Promtail for this logging pipeline.
- A Kubernetes cluster deletion removes Kubernetes resources. It does not
  automatically recreate Helm releases, ConfigMaps, or other Kubernetes
  infrastructure from the Docker Compose file.
