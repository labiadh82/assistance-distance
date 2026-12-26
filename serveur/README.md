# Serveur Aidorix

- `serveur-comptes.patch` : modifications d'Aidorix (décembre 2026) apportées à
  [rustdesk-server](https://github.com/rustdesk/rustdesk-server) 1.1.16 (AGPL-3.0). Depuis le dossier de cette version,
  avec ses sous-modules : `git apply serveur-comptes.patch && cargo build --release`.
- `comptes.py` : service des comptes (AGPL-3.0), Python 3.11 ou plus, sans dépendance.

`COMPTES_ADRESSE` donne au serveur l'adresse interne du service. `COMPTES_OBLIGATOIRE=Y` refuse le contrôle d'un
ordinateur sans compte accepté.

## Autres composants d'Aidorix

- Application : version modifiée de [RustDesk](https://github.com/rustdesk/rustdesk), © Purslane Tech Pte. Ltd., AGPL-3.0.
  Bibliothèque commune : [hbb_common](https://github.com/labiadh82/hbb_common/tree/version-perso).
- Réunions vidéo : [Jitsi Meet](https://github.com/jitsi/jitsi-meet), Apache 2.0, avec une apparence modifiée par Aidorix.
- Icônes du site : [Lucide](https://lucide.dev/license), ISC.
