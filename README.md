# Blog-Plattform für Kubernetes auf Raspberry Pi

Minimalistische Blog-Plattform mit S3-Objektspeicher-Backend für die System Design Übung.

## Projektstruktur

```
blog-platform/
├── src/main/java/de/thd/blogplatform/
│   ├── BlogPlatformApplication.java    # Main Class
│   ├── model/
│   │   └── Article.java                # Artikel-Datenmodell
│   ├── service/
│   │   └── ArticleService.java         # S3-Integration & Business Logic
│   ├── controller/
│   │   └── ArticleController.java      # REST API Endpoints
│   └── config/
│       └── S3Config.java               # S3 Client Konfiguration
├── k8s/                                # Kubernetes Manifeste
│   ├── 01-namespace.yaml
│   ├── 02-secret.yaml
│   ├── 03-configmap.yaml
│   ├── 04-deployment.yaml
│   ├── 05-service.yaml
│   ├── 06-ingress.yaml
│   └── 07-minio.yaml
├── Dockerfile                          # Multi-Stage Build für ARM
├── pom.xml                             # Maven Dependencies
└── README.md
```

## Technologie-Stack

- **Java 17** + **Spring Boot 3.2**
- **AWS S3 SDK 2.x** (S3-kompatibel)
- **Maven** für Build Management
- **Docker** (Multi-Stage Build für ARM)
- **Kubernetes** (k3s auf Raspberry Pi)
- **MinIO** als S3-kompatibler Objektspeicher

## API Endpoints

### 1. Artikel erstellen
```bash
POST /articles
Content-Type: application/json

{
  "title": "Mein erster Artikel",
  "author": "Gruppe 3",
  "body": "Dies ist ein Beispielartikel."
}
```

**Response:**
```json
{
  "id": "550e8400-e29b-41d4-a716-446655440000",
  "title": "Mein erster Artikel",
  "author": "Gruppe 3",
  "createdAt": "2026-03-16T10:15:00Z",
  "body": "Dies ist ein Beispielartikel."
}
```

### 2. Alle Artikel abrufen
```bash
GET /articles
```

**Response:**
```json
[
  {
    "id": "550e8400-e29b-41d4-a716-446655440000",
    "title": "Mein erster Artikel",
    "author": "Gruppe 3",
    "createdAt": "2026-03-16T10:15:00Z",
    "body": "Dies ist ein Beispielartikel."
  }
]
```

### 3. Einzelnen Artikel abrufen
```bash
GET /articles/{id}
```

## Installation & Deployment

### Schritt 1: Docker Image bauen

```bash
# Auf Ihrem Entwicklungsrechner oder direkt auf rpi-1:
cd blog-platform

# Für ARM-Architektur bauen
docker build -t blog-platform:1.0.0 .

# Oder mit buildx für Multi-Platform:
docker buildx build --platform linux/arm64 -t blog-platform:1.0.0 .
```

**Wichtig für Raspberry Pi:**
Da k3s ein lokales Image-Repository hat, müssen Sie das Image entweder:
- Direkt auf einem der Pis bauen, ODER
- In eine Registry pushen und von dort pullen, ODER
- Als tar exportieren und auf jedem Node importieren

```bash
# Option 1: Image exportieren
docker save blog-platform:1.0.0 > blog-platform.tar

# Auf jeden Raspberry Pi kopieren
scp blog-platform.tar pi@rpi-1:/tmp/
scp blog-platform.tar pi@rpi-2:/tmp/
scp blog-platform.tar pi@rpi-3:/tmp/
scp blog-platform.tar pi@rpi-4:/tmp/

# Auf jedem Pi importieren
ssh pi@rpi-1 "sudo k3s ctr images import /tmp/blog-platform.tar"
ssh pi@rpi-2 "sudo k3s ctr images import /tmp/blog-platform.tar"
ssh pi@rpi-3 "sudo k3s ctr images import /tmp/blog-platform.tar"
ssh pi@rpi-4 "sudo k3s ctr images import /tmp/blog-platform.tar"
```

### Schritt 2: MinIO (S3-Speicher) deployen

```bash
# MinIO im Cluster deployen
kubectl apply -f k8s/01-namespace.yaml
kubectl apply -f k8s/07-minio.yaml

# Warten bis MinIO läuft
kubectl wait --for=condition=ready pod -l app=minio -n blog-platform --timeout=120s

# MinIO Bucket erstellen (einmalig)
# Port-Forward zum MinIO Service
kubectl port-forward -n blog-platform svc/minio-service 9000:9000 &

# Mit mc (MinIO Client) Bucket erstellen:
# Installation: https://min.io/docs/minio/linux/reference/minio-mc.html
mc alias set local http://localhost:9000 minioadmin minioadmin
mc mb local/blog-articles

# Oder über die Web-Konsole:
kubectl port-forward -n blog-platform svc/minio-service 9001:9001
# Dann Browser: http://localhost:9001
# Login: minioadmin / minioadmin
```

### Schritt 3: Blog-Plattform deployen

```bash
# Secrets und ConfigMap anpassen (falls nötig)
# Bearbeiten Sie k8s/02-secret.yaml und k8s/03-configmap.yaml

# Alle Ressourcen deployen
kubectl apply -f k8s/02-secret.yaml
kubectl apply -f k8s/03-configmap.yaml
kubectl apply -f k8s/04-deployment.yaml
kubectl apply -f k8s/05-service.yaml
kubectl apply -f k8s/06-ingress.yaml

# Status überprüfen
kubectl get all -n blog-platform

# Logs anschauen
kubectl logs -n blog-platform -l app=blog-platform --tail=50
```

### Schritt 4: Anwendung testen

```bash
# Port-Forward für lokalen Zugriff
kubectl port-forward -n blog-platform svc/blog-platform-service 8080:80

# Artikel erstellen
curl -X POST http://localhost:8080/articles \
  -H "Content-Type: application/json" \
  -d '{
    "title": "Kubernetes Test",
    "author": "Gruppe 3",
    "body": "Dieser Artikel wird in S3 gespeichert!"
  }'

# Alle Artikel abrufen
curl http://localhost:8080/articles

# Einzelnen Artikel abrufen (ID aus vorheriger Response)
curl http://localhost:8080/articles/{id}
```

## S3-Speicherstruktur

Artikel werden im S3-Bucket wie folgt gespeichert:

```
blog-articles/
└── articles/
    ├── 550e8400-e29b-41d4-a716-446655440000.json
    ├── 660f9511-f3ac-52e5-b827-557766551111.json
    └── 770g0622-g4bd-63f6-c938-668877662222.json
```

Jede `.json` Datei enthält:
```json
{
  "id": "550e8400-e29b-41d4-a716-446655440000",
  "title": "Mein Artikel",
  "author": "Autor Name",
  "createdAt": "2026-03-16T10:15:00Z",
  "body": "Artikeltext..."
}
```

## Tests

### Test 1: Persistenz bei Pod-Neustart

```bash
# Artikel erstellen
curl -X POST http://localhost:8080/articles \
  -H "Content-Type: application/json" \
  -d '{"title":"Test","author":"Tester","body":"Persistenz-Test"}'

# Pod löschen (wird automatisch neu erstellt)
kubectl delete pod -n blog-platform -l app=blog-platform

# Warten bis neuer Pod läuft
kubectl wait --for=condition=ready pod -l app=blog-platform -n blog-platform

# Artikel sollten noch da sein
curl http://localhost:8080/articles
```

**Erwartung:** Alle Artikel sind noch vorhanden, da sie in S3 (nicht lokal) gespeichert sind.

### Test 2: Node-Ausfall simulieren

```bash
# Node identifizieren, auf dem die Blog-App läuft
kubectl get pods -n blog-platform -o wide

# Node "abtrennen" (auf dem Control Plane):
kubectl drain rpi-2 --ignore-daemonsets --delete-emptydir-data

# Pod wird auf anderen Node verschoben
kubectl get pods -n blog-platform -o wide

# Artikel testen
curl http://localhost:8080/articles

# Node wieder aktivieren
kubectl uncordon rpi-2
```

**Erwartung:** Pod wird auf anderen Node neu geplant, Daten bleiben erhalten.

## Umgebungsvariablen

Die Anwendung verwendet folgende Umgebungsvariablen (konfiguriert über ConfigMap/Secret):

| Variable | Beschreibung | Beispiel |
|----------|--------------|----------|
| `S3_ENDPOINT` | S3 Endpoint URL | `http://minio-service.blog-platform.svc.cluster.local:9000` |
| `S3_ACCESS_KEY` | S3 Access Key | `minioadmin` |
| `S3_SECRET_KEY` | S3 Secret Key | `minioadmin` |
| `S3_BUCKET` | S3 Bucket Name | `blog-articles` |
| `S3_REGION` | S3 Region | `us-east-1` |

## Architektur

```
┌─────────────┐
│   Benutzer  │
└──────┬──────┘
       │ HTTP
       ▼
┌─────────────────────────────────────┐
│         Kubernetes Cluster          │
│  ┌──────────────────────────────┐   │
│  │  Ingress / Service           │   │
│  └────────────┬─────────────────┘   │
│               │                     │
│  ┌────────────▼─────────────────┐   │
│  │  Blog-Platform Pods (2x)     │   │
│  │  - Zustandslos               │   │
│  │  - Horizontal skalierbar     │   │
│  └────────────┬─────────────────┘   │
│               │ S3 API              │
│  ┌────────────▼─────────────────┐   │
│  │  MinIO (S3-Objektspeicher)   │   │
│  │  - Zustandsbehaftet          │   │
│  │  - Persistente Speicherung   │   │
│  └──────────────────────────────┘   │
└─────────────────────────────────────┘
```

### Komponenten-Übersicht

| Komponente | Typ | Replicas | Zustand |
|------------|-----|----------|---------|
| Blog-Platform | Deployment | 2 | **Zustandslos** |
| MinIO | Deployment | 1 | **Zustandsbehaftet** |
| Service | ClusterIP | - | - |
| Ingress | - | - | - |

## Architekturentscheidungen

### Warum S3 statt lokalem Speicher?

**Vorteile:**
- ✅ **Entkopplung**: Anwendung und Daten sind getrennt
- ✅ **Skalierbarkeit**: Beliebig viele App-Pods können auf dieselben Daten zugreifen
- ✅ **Persistenz**: Daten überleben Pod/Node-Ausfälle
- ✅ **Horizontal Scaling**: Mehrere Replicas möglich ohne Sync-Probleme
- ✅ **Cloud-Ready**: Einfacher Wechsel zu AWS S3, Google Cloud Storage, etc.

**Nachteile:**
- ❌ Netzwerk-Latenz bei jedem Zugriff
- ❌ Zusätzliche Komplexität (S3-Service erforderlich)
- ❌ Abhängigkeit von externem Service

### Single Points of Failure (SPOF)

| Komponente | SPOF? | Risiko | Lösung |
|------------|-------|--------|--------|
| Blog-Platform Pods | ❌ Nein | Niedrig | 2+ Replicas |
| MinIO Pod | ✅ **JA** | **Hoch** | StatefulSet + PVC verwenden |
| Control Plane (rpi-1) | ✅ **JA** | **Hoch** | Multi-Master Setup |
| Netzwerk | ✅ JA | Mittel | Redundante Switches |

### Skalierung für hohe Last

Wenn mehr Zugriffe erwartet werden:

1. **Blog-Platform**: 
   - Horizontal skalieren: `kubectl scale deployment blog-platform --replicas=5`
   - Load Balancing automatisch durch Service

2. **MinIO**:
   - Distributed MinIO Cluster (4+ Nodes)
   - Oder Wechsel zu managed S3 (AWS, GCS)

3. **Caching**:
   - Redis für häufig abgerufene Artikel
   - CDN für statische Inhalte

4. **Datenbank**:
   - Artikel-Metadaten in PostgreSQL
   - Volltext in S3

## Troubleshooting

### Pods starten nicht
```bash
kubectl describe pod -n blog-platform -l app=blog-platform
kubectl logs -n blog-platform -l app=blog-platform
```

### S3-Verbindung schlägt fehl
```bash
# MinIO läuft?
kubectl get pods -n blog-platform -l app=minio

# Network Policy blockiert?
kubectl get networkpolicies -n blog-platform

# DNS auflösen?
kubectl run -it --rm debug --image=busybox --restart=Never -- nslookup minio-service.blog-platform.svc.cluster.local
```

### Bucket existiert nicht
```bash
# MinIO Console öffnen und Bucket manuell erstellen
kubectl port-forward -n blog-platform svc/minio-service 9001:9001
# Browser: http://localhost:9001
```

## Weitere Verbesserungen

- [ ] Liveness/Readiness Probes für MinIO
- [ ] PersistentVolumeClaim für MinIO statt emptyDir
- [ ] Monitoring mit Prometheus
- [ ] Helm Chart für einfacheres Deployment
- [ ] CI/CD Pipeline
- [ ] Integration Tests
- [ ] Authentication & Authorization
- [ ] Rate Limiting
- [ ] Artikel-Update und -Delete Endpoints

## Lizenz

Projekt für die System Design Übung an der TH Deggendorf.
