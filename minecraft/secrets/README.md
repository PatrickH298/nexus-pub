# minecraft/secrets

Nothing here is committed but this file. On Nexus, infra-ansible places one
link in this directory:

- `cf_api_key`: to `/srv/secrets/minecraft/cf_api_key`, written from the vault
  (`vault_minecraft_cf_api_key`, infra-ansible-private), root, mode 0400. The
  CurseForge API key AUTO_CURSEFORGE needs. A file, not an environment value:
  the key contains `$`, which Compose would read as a variable.
