# Schnellstart-Anleitung

## Voraussetzungen

- ✅ 4 Raspberry Pis mit Raspberry Pi OS
- ✅ k3s Cluster eingerichtet (1 Control Plane + 3 Worker)
- ✅ kubectl auf Ihrem PC installiert und konfiguriert
- ✅ Docker auf Ihrem PC oder auf rpi-1 installiert

## Setup in 5 Schritten

### 1. Projekt herunterladen

```bash
# Auf Ihrem Entwicklungsrechner
git clone <your-repo>
cd blog-platform
```

### 2. Docker Image bauen

**Option A: Auf Ihrem PC bauen (empfohlen)**
```bash
# ARM-kompatibles Image bauen
docker buildx build --platform linux/arm64 -t blog-platform:1.0.0 .

# Image exportieren
docker save blog-platform:1.0.0 > blog-platform.tar

# Auf alle Pis kopieren und importieren
for node in rpi-1 rpi-2 rpi-3 rpi-4; do
  scp blog-platform.tar pi@${node}:/tmp/
  ssh pi@${node} "sudo k3s ctr images import /tmp/blog-platform.tar && rm /tmp/blog-platform.tar"
done

rm blog-platform.tar
```

**Option B: Direkt auf rpi-1 bauen**
```bash
# Projekt auf rpi-1 kopieren
scp -r blog-platform pi@rpi-1:~/

# SSH zu rpi-1
ssh pi@rpi-1

# Image bauen
cd blog-platform
docker build -t blog-platform:1.0.0 .

# Auf andere Nodes verteilen
docker save blog-platform:1.0.0 > /tmp/blog-platform.tar
for node in rpi-2 rpi-3 rpi-4; do
  scp /tmp/blog-platform.tar pi@${node}:/tmp/
  ssh pi@${node} "sudo k3s ctr images import /tmp/blog-platform.tar"
done
```

### 3. MinIO deployen

```bash
# Namespace erstellen
kubectl apply -f k8s/01-namespace.yaml

# MinIO deployen
kubectl apply -f k8s/07-minio.yaml

# Warten bis bereit
kubectl wait --for=condition=ready pod -l app=minio -n blog-platform --timeout=120s
```

### 4. MinIO Bucket erstellen

**Option A: Mit MinIO Client (mc)**
```bash
# Port-Forward zu MinIO
kubectl port-forward -n blog-platform svc/minio-service 9000:9000 &

# mc installieren (falls nicht vorhanden)
# Linux/Mac:
wget https://dl.min.io/client/mc/release/linux-amd64/mc
chmod +x mc
sudo mv mc /usr/local/bin/

# Windows: https://dl.min.io/client/mc/release/windows-amd64/mc.exe

# MinIO konfigurieren
mc alias set local http://localhost:9000 minioadmin minioadmin

# Bucket erstellen
mc mb local/blog-articles

# Port-Forward beenden
killall kubectl
```

**Option B: Über Web-Konsole**
```bash
# Port-Forward zur Web-Konsole
kubectl port-forward -n blog-platform svc/minio-service 9001:9001

# Browser öffnen: http://localhost:9001
# Login: minioadmin / minioadmin
# Buckets → Create Bucket → "blog-articles"
```

### 5. Blog-Plattform deployen

```bash
# Alle Ressourcen deployen
kubectl apply -f k8s/02-secret.yaml
kubectl apply -f k8s/03-configmap.yaml
kubectl apply -f k8s/04-deployment.yaml
kubectl apply -f k8s/05-service.yaml
kubectl apply -f k8s/06-ingress.yaml

# Warten bis bereit
kubectl wait --for=condition=ready pod -l app=blog-platform -n blog-platform --timeout=120s

# Status prüfen
kubectl get all -n blog-platform
```

## Testen

### Port-Forward einrichten

```bash
kubectl port-forward -n blog-platform svc/blog-platform-service 8080:80
```

### API testen

**Artikel erstellen:**
```bash
curl -X POST http://localhost:8080/articles \
  -H "Content-Type: application/json" \
  -d '{
    "title": "Mein erster Artikel",
    "author": "Ihre Gruppe",
    "body": "Dies ist ein Test-Artikel für die System Design Übung."
  }'
```

**Alle Artikel abrufen:**
```bash
curl http://localhost:8080/articles
```

**Einzelnen Artikel abrufen:**
```bash
curl http://localhost:8080/articles/{id}
```

### Automatisierte Tests

```bash
# Test-Script ausführen
./test-api.sh cluster
```

## Wichtige Befehle

### Status überprüfen
```bash
kubectl get pods -n blog-platform
kubectl get svc -n blog-platform
kubectl logs -n blog-platform -l app=blog-platform --tail=50
```

### Deployment skalieren
```bash
kubectl scale deployment blog-platform --replicas=3 -n blog-platform
```

### Pod neu starten
```bash
kubectl delete pod -n blog-platform -l app=blog-platform
```

### Node-Ausfall simulieren
```bash
# Node identifizieren
kubectl get pods -n blog-platform -o wide

# Node "drain" (Pods verschieben)
kubectl drain rpi-2 --ignore-daemonsets --delete-emptydir-data

# Später wieder aktivieren
kubectl uncordon rpi-2
```

## Troubleshooting

### Pod startet nicht
```bash
# Pod-Details anzeigen
kubectl describe pod -n blog-platform <pod-name>

# Logs anzeigen
kubectl logs -n blog-platform <pod-name>
```

### S3-Verbindung schlägt fehl
```bash
# MinIO läuft?
kubectl get pods -n blog-platform -l app=minio

# MinIO Service erreichbar?
kubectl run -it --rm debug --image=busybox --restart=Never -n blog-platform -- \
  wget -O- http://minio-service:9000
```

### Image Pull Error
```bash
# Image auf allen Nodes vorhanden?
for node in rpi-1 rpi-2 rpi-3 rpi-4; do
  echo "=== $node ==="
  ssh pi@${node} "sudo k3s crictl images | grep blog-platform"
done
```

## Nächste Schritte

- 📊 Architekturdiagramm erstellen (siehe ARCHITECTURE.md)
- 📝 Reflexion schreiben
- 📸 Screenshots machen
- 🎤 Präsentation vorbereiten

## Häufige Fehler

| Problem | Ursache | Lösung |
|---------|---------|--------|
| `ImagePullBackOff` | Image nicht auf Node | Image auf alle Nodes kopieren |
| `CrashLoopBackOff` | S3-Verbindung fehlgeschlagen | MinIO Status prüfen, ConfigMap prüfen |
| `Pending` Pod | Keine Ressourcen | `kubectl describe pod` für Details |
| 404 bei `/articles` | Falscher Path | Sollte `/articles/` mit Slash sein |

## Kontakt

Bei Fragen: [Ihre Kontaktdaten]
