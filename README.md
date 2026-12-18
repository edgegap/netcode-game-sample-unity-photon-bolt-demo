# Photon Bolt Demo Game for Edgegap

![Add Edgegap dedicated game servers to a Unity game that uses Photon Bolt.](docs/images/card.jpg)

This repository contains a small Unity project to be used as a demo in order to facilitate the transition to containers for developers using Photon Bolt.

To get started, you can clone this repository and follow the documentation [here](https://docs.edgegap.com/docs/sample-projects/photon-bolt-on-arbitrium)

## Set up with the API

Build your Linux server image with the Edgegap plugin (**Tools / Edgegap Hosting**), then let `scripts/edgegap-setup.sh` (or `scripts/edgegap-setup.ps1` on PowerShell) do the rest: it creates your container registry, pushes the image with a short-lived credential, and creates the application and version (1 vCPU, 2 GB, UDP port named `gameport`). It reads your API token (dashboard: **User Settings > Tokens**) from the environment, can be run again safely, and deletes the credential when it finishes:

```bash
export EDGEGAP_API_TOKEN="token <your API token>"
scripts/edgegap-setup.sh --image <your local server image> --port 5000      # PowerShell: scripts/edgegap-setup.ps1 -Image <your local server image> -Port 5000
```

It prints the application and version name (default app `photon-bolt-demo`, version = the UTC tag). `--app` and `--tag` change them; `--port` is the UDP port your Bolt server listens on. The `.sh` version needs `curl` and `jq`.

The same steps with curl:

```bash
AUTH="Authorization: $EDGEGAP_API_TOKEN"
# 1. Your registry (the same one every time)
curl -s -X POST https://api.edgegap.com/v3/container-registry -H "$AUTH"                    # -> registry_host, project
# 2. A short-lived credential (valid 24 h)
curl -s -X POST https://api.edgegap.com/v3/container-registry/short-lived-credentials \
  -H "$AUTH" -H 'content-type: application/json' -d '{"label":"bolt-demo"}'                  # -> id, username, secret
echo "<secret>" | docker login registry.edgegap.com --username "<username>" --password-stdin
docker tag <your local server image> registry.edgegap.com/<project>/photon-bolt-demo:<tag>
docker push registry.edgegap.com/<project>/photon-bolt-demo:<tag>
curl -s -X DELETE https://api.edgegap.com/v3/container-registry/short-lived-credentials/<id> -H "$AUTH"
# 3. Application and version
curl -s -X POST https://api.edgegap.com/v1/app -H "$AUTH" -H 'content-type: application/json' \
  -d '{"name":"photon-bolt-demo","is_active":true,"image":"<base64 icon>"}'
curl -s -X POST https://api.edgegap.com/v1/app/photon-bolt-demo/version -H "$AUTH" -H 'content-type: application/json' -d '{
  "name":"<tag>","is_active":true,"docker_repository":"registry.edgegap.com","registry_profile":"Edgegap",
  "docker_image":"<project>/photon-bolt-demo","docker_tag":"<tag>","req_cpu":1024,"req_memory":2048,"req_video":0,"max_duration":60,
  "ports":[{"port":5000,"protocol":"UDP","to_check":false,"tls_upgrade":false,"name":"gameport"}]}'
# 4. Deploy it close to a player
curl -s -X POST https://api.edgegap.com/v1/deploy -H "$AUTH" -H 'content-type: application/json' \
  -d '{"app_name":"photon-bolt-demo","version_name":"<tag>","ip_list":["<a player IP>"]}'
```

The Edgegap dashboard offers the same steps if you prefer clicking.
