# Changelog

Todos los cambios notables de Git Profile Switcher se documentan en este archivo.
El formato sigue [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y el
versionado usa [SemVer](https://semver.org/lang/es/).

## [2.0.0] - 2026-12-29

Reescritura completa de la aplicación en Blood con una interfaz nativa propia.

### Añadido

- **Reescrito en Blood**: aplicación de escritorio y CLI en un solo ejecutable, sin dependencias externas de runtime.
- **Identidad Cream / Tinta**: tema claro cálido (Cream, por defecto) y tema oscuro (Tinta), con persistencia en `settings.json`.
- **Vista previa en vivo tipo git diff**: el panel lateral muestra `-` lo actual, `+` lo nuevo y `=` lo que no cambia antes de aplicar.
- **Deshacer último cambio**: restaura git global, bloque SSH y perfil activo desde `undo.json`.
- **Ajustes**: tema, reducir movimiento, confirmar antes de aplicar, importar perfiles automáticamente y ajustes avanzados.
- **Paleta de comandos** (`Ctrl+K`) y atajos de teclado (`Ctrl+N`, `Ctrl+S`, `Ctrl+Enter`, `Ctrl+F`, `Ctrl+,`).
- **Acerca**: información del proyecto, cómo funciona, atajos y enlaces a repositorio, sitio web y problemas.
- **Extras de perfil**: llave de firma (`user.signingkey` + `commit.gpgsign`), rama inicial (`init.defaultBranch`) y configuración extra.
- **Respaldo**: exportar e importar perfiles desde `profiles.backup.json`.
- **CLI**: `list`, `status`, `preview`, `use`/`apply`, `import`, `undo`, `export-backup`, `import-backup`, `version`, `help`.

### Cambiado

- Interfaz "Identity Wallet": barra superior con estado del perfil activo, billetera de perfiles con color por identidad, pase de identidad y pestañas Perfil / Ajustes / Acerca.
- El bloque administrado de `~/.ssh/config` se actualiza sin duplicarse y respeta CRLF/LF.
- La importación del sistema detecta perfiles `includeIf` (incluidas rutas relativas), llaves SSH y cuentas de GitHub CLI sin exponer tokens.

### Corregido

- El correo del perfil activo ya no se parte en dos líneas en la barra lateral (elipsis real `…`).
- Los modales de vista previa y resultado calculan su altura según el contenido y ya no recortan la última fila.
