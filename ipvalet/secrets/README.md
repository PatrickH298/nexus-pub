# ipvalet/secrets

Nothing here is committed but this file. On Nexus, infra-ansible places three
links in this directory, each to a file it writes from the vault under
`/srv/secrets/ipvalet/`, owned by 65532 (the images' user) with mode 0400:

| Link | Vault variable | What |
| --- | --- | --- |
| `dashboard_api_key` | `vault_ipvalet_dashboard_api_key` | The admin key the dashboard uses for every API call |
| `unifi_worker_key` | `vault_ipvalet_unifi_worker_key` | The UniFi worker's key, from its page in the dashboard |
| `unifi_controller_key` | `vault_ipvalet_unifi_controller_key` | A UniFi Network API key for the router, for this worker only |

The vault is infra-ansible-private's `inventory/host_vars/nexus/vault.yml`.
