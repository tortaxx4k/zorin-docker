# Zorin OS dans Docker

Lancez l'installateur officiel de Zorin OS dans une machine virtuelle QEMU, puis accédez-y depuis votre navigateur avec noVNC. L'image ISO est téléchargée depuis le lien officiel Zorin ; elle n'est pas redistribuée dans ce dépôt ni dans l'image Docker.

> Ce projet indépendant n'est ni affilié à Zorin OS ni approuvé par ses développeurs.

## Démarrage rapide

Prérequis : Docker avec Compose v2. Sous Linux, Docker peut utiliser KVM pour accélérer la VM. Sans KVM (notamment dans GitHub Codespaces ou Docker Desktop), QEMU passe automatiquement en émulation logicielle, nettement plus lente.

```sh
git clone https://github.com/tortaxx4k/zorin-docker.git
cd zorin-docker
docker compose up -d --build
```

Ouvrez [http://localhost:8006](http://localhost:8006) : la racine redirige directement vers la console de la VM. Le disque virtuel `storage/zorin.qcow2` est conservé entre les redémarrages.

Le disque virtuel est essayé avant l'ISO. Au premier démarrage, comme il est vide, la VM lance automatiquement l'installateur depuis l'ISO ; après l'installation, les redémarrages démarrent sur Zorin au lieu de relancer l'installateur.

```sh
docker compose up -d --force-recreate zorin
```

## GitHub Codespaces

### Démarrage automatique

1. Sur GitHub, cliquez sur **Code → Codespaces → Create codespace on main**.
2. Attendez la création du Codespace et le premier téléchargement de l'ISO Zorin. Le visualiseur noVNC apparaît immédiatement ; la VM devient connectable une fois l'ISO téléchargée et QEMU démarré.
3. Le navigateur ouvre directement la console de la VM via la racine du port 8006.

La configuration `.devcontainer/devcontainer.json` installe Docker-in-Docker, récupère l'image GHCR et démarre la VM automatiquement à chaque démarrage du Codespace. Elle lie aussi le port au réseau du Codespace pour que le transfert de port puisse l'atteindre ; ce port reste privé par défaut. En Docker local, le port reste limité à `localhost`. Le disque et l'ISO sont conservés dans `storage/` avec les fichiers du Codespace. À défaut de KVM, la VM utilise l'émulation logicielle. La mémoire et les cœurs CPU sont détectés automatiquement depuis les ressources visibles par le conteneur ; QEMU reçoit 75 % de la mémoire détectée afin de laisser une marge au système et au conteneur.

Pour consulter les logs ou arrêter la VM depuis le terminal du Codespace :

```sh
docker compose logs -f zorin
docker compose down
```

## Workflow GitHub Actions

Le workflow **Build and publish container** (`.github/workflows/publish.yml`) construit l'image Linux `amd64` et la publie sur GitHub Container Registry (GHCR) :

- Une pull request vers `main` vérifie que l'image se construit, sans la publier.
- Un push sur `main` publie `ghcr.io/tortaxx4k/zorin-docker:main` et `:latest`.
- Un tag Git commençant par `v` publie aussi l'image avec ce tag, par exemple `:v1.0.0`.
- Pour le lancer manuellement, ouvrez l'onglet **Actions**, choisissez **Build and publish container**, puis **Run workflow**.

Le workflow dispose déjà des permissions nécessaires via `GITHUB_TOKEN` ; aucun secret supplémentaire n'est requis. Il construit et publie l'image, mais ne laisse pas tourner la VM Zorin. Pour démarrer la VM avec l'image publiée :

```sh
docker pull ghcr.io/tortaxx4k/zorin-docker:latest
docker run -d --name zorin-os \
  -p 127.0.0.1:8006:6080 \
  -v "$PWD/storage:/storage" \
  ghcr.io/tortaxx4k/zorin-docker:latest
```

Sur un hôte Linux avec KVM, ajoutez `--device /dev/kvm`. L'image est publique et peut être récupérée sans `docker login`.

## Utilisation sans Compose

```sh
docker build -t zorin-docker .
docker run -d --name zorin-os \
  -p 8006:6080 \
  -v "$PWD/storage:/storage" \
  zorin-docker
```

Sur un hôte Linux avec KVM, ajoutez `--device /dev/kvm` à la commande ci-dessus, ou utilisez le fichier Compose d'extension :

```sh
docker compose -f compose.yaml -f compose.kvm.yaml up -d
```

Sous PowerShell, remplacez le montage par `-v "${PWD}/storage:/storage"`.

## Configuration

Les paramètres peuvent être définis dans `compose.yaml` ou passés avec `-e` à `docker run`.

| Variable | Défaut | Description |
| --- | --- | --- |
| `ISO_URL` | `https://zrn.co/18core64` | URL de l'ISO si aucune ISO n'est déjà présente |
| `ISO_PATH` | `/storage/zorin-os.iso` | Chemin de l'ISO dans le conteneur |
| `DISK_PATH` | `/storage/zorin.qcow2` | Chemin du disque virtuel persistant |
| `DISK_SIZE` | `64G` | Taille initiale du disque, uniquement à sa création |
| `RAM_SIZE` | `auto` (75 % de la mémoire détectée) | Mémoire allouée à la VM ; remplacez `auto` par une valeur comme `4G` pour la fixer |
| `CPU_CORES` | `auto` (cœurs CPU détectés) | Nombre de processeurs virtuels ; remplacez `auto` par un nombre comme `2` pour le fixer |
| `BOOT_ORDER` | `cd` | Ordre de démarrage QEMU : `c` (disque) puis `d` (ISO) |
| `KVM` | `auto` | Mettre à `off` pour forcer l'émulation logicielle |

Une ISO locale peut remplacer le téléchargement automatique en la plaçant dans `storage/zorin-os.iso`, ou en montant un fichier ISO et en définissant `ISO_PATH`. Pour choisir une autre édition ou version, fournissez une `ISO_URL` officielle.

Le service noVNC n'a pas d'authentification intégrée. Gardez le port 8006 privé et ne l'exposez pas directement à Internet. Compose construit l'image localement à partir du `Dockerfile`.
