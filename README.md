# Git Profile Switcher

Aplicación de escritorio nativa escrita 100 % en Blood para guardar perfiles de Git y cambiar de identidad (git global, SSH y GitHub CLI) con un clic.

![Build](https://github.com/Canopus44/git-profile-switcher/actions/workflows/build.yml/badge.svg)
![Pages](https://github.com/Canopus44/git-profile-switcher/actions/workflows/pages.yml/badge.svg)
[![Licencia: MIT](https://img.shields.io/badge/licencia-MIT-8F5B22.svg)](LICENSE)

**Versión 2.0.0** · Reescrita desde cero en Blood (antes .NET/Avalonia) · Solo Windows x64

[Sitio web](https://canopus44.github.io/git-profile-switcher/) · [Descargas](https://github.com/Canopus44/git-profile-switcher/releases/latest) · [Repositorio](https://github.com/Canopus44/git-profile-switcher)

![Captura](docs/screenshot.png)

## Interfaz

Identidad visual **Cream & Ink**: tema **Cream** (claro, por defecto) y tema **Tinta** (oscuro), seleccionables en Ajustes.

- **Barra superior** con la marca, el pill de estado del perfil activo y el acceso a Ajustes. Navegación por pestañas: **Perfil · Ajustes · Acerca**.
- **Wallet de perfiles**: tarjetas con color de identidad por perfil (avatar con iniciales, chips SSH / GH / GPG e indicador **Activo**) y buscador.
- **Pase de identidad** del perfil seleccionado: nombre, email, chips de cuenta `gh`, llave SSH, firma, rama y config extra, con botones **Duplicar** y **Eliminar**.
- **Vista previa en vivo** tipo diff de Git (`=` sin cambios, `-` valor actual, `+` valor nuevo) de `user.name`, `user.email` y del resto de cambios (firma, rama, config extra, bloque SSH y `gh`), siempre visible mientras editas.
- **Paleta de comandos** (`Ctrl+K` o el pill «Ctrl K» de la barra lateral): cambiar de perfil, nuevo, guardar, previsualizar y aplicar, importar, deshacer, respaldos, ir a Ajustes o Acerca y cambiar tema.
- **Modales de confirmación** (aplicar, eliminar, deshacer, restaurar ajustes) y reporte de resultado paso a paso (✓ / ⚠ / ✕).
- **Estado vacío** con pasos 1-2-3 y acciones **Crear perfil** e **Importar del sistema**.

## Características

### Perfiles

Cada perfil guarda:

| Campo | Detalle |
|---|---|
| Nombre | Identificador visible del perfil. |
| Cuenta `gh` | Opcional; sugiere las cuentas detectadas en GitHub CLI. |
| `user.name` / `user.email` | Identidad de Git global. |
| Ruta de llave SSH | Opcional. |
| Llave de firma | Avanzado: `user.signingkey` + `commit.gpgsign=true`. |
| Rama inicial | Avanzado: `init.defaultBranch`. |
| Config extra | Avanzado: pares `clave = valor` separados por `;`, por ejemplo `core.autocrlf = input; pull.rebase = true`. |

### Aplicación segura

- **Previsualización con confirmación**: antes de aplicar puedes revisar el diff en vivo y los comandos exactos, incluido el cambio en SSH.
- **Aplicación paso a paso con reporte (✓ / ⚠ / ✕)**: `git config --global user.name` y `user.email` + verificación de `user.email`, firma, rama, config extra, bloque SSH gestionado y `gh auth switch --user`.
- **Bloque SSH gestionado** en `~/.ssh/config`, delimitado por:

  ```text
  # >>> git-profile-switch (managed, do not edit) >>>
  Host github.com
    HostName github.com
    User git
    IdentitiesOnly yes
    IdentityFile <ruta>
  # <<< git-profile-switch <<<
  ```

  Preserva el resto del archivo y su estilo de saltos de línea. Si existe un `Host github.com` manual fuera del bloque, aborta con error sin escribir.
- **Detección automática**: en la primera ejecución sin perfiles los importa solo; el botón **Importar del sistema** lee:
  - `~/.gitconfig`
  - bloques `includeIf ... path=...` (nombre derivado del archivo: `.gitconfig-trabajo` → `Trabajo`)
  - llaves `~/.ssh/id_*` (empareja el sufijo con el nombre)
  - cuentas de `gh` en `%APPDATA%\GitHub CLI\hosts.yml` (solo usuarios, nunca tokens)
- **Detección de drift**: avisa con la pill «Desincronizado» y «git global: \<email\>» (clic para refrescar) si tu Git global no coincide con el perfil activo.
- **Deshacer último cambio**: antes de aplicar guarda un snapshot (valores globales de las claves tocadas, contenido previo de `~/.ssh/config` y perfil activo) y lo restaura desde la barra lateral, con confirmación.

### Gestión y ajustes

- Búsqueda de perfiles, duplicar (nombre «(copia)»), eliminar con confirmación y guardar.
- Respaldo: **Exportar respaldo** / **Importar respaldo** (`profiles.backup.json` en la carpeta de configuración).
- Atajos: `Ctrl+N` Nuevo · `Ctrl+S` Guardar · `Ctrl+Enter` Previsualizar y aplicar · `Ctrl+F` Buscar · `Ctrl+K` Paleta de comandos · `Ctrl+,` Ajustes · `Esc` cierra modales.

Los **Ajustes** se guardan en `%APPDATA%\GitProfileSwitcher\settings.json` y se aplican al instante, sin botón Guardar:

| Ajuste | Efecto |
|---|---|
| Tema | **Cream** (claro) o **Tinta** (oscuro). |
| Reducir movimiento | Desactiva animaciones y transiciones. |
| Confirmar antes de aplicar | Muestra el resumen de cambios antes de aplicar. Si se desactiva, «Previsualizar y aplicar» aplica directo tras validar; la vista previa en vivo sigue visible. |
| Importar perfiles automáticamente | Al iniciar sin perfiles, detecta los del sistema. |
| Abrir ajustes avanzados | Muestra firma, rama y config extra al editar. |

En la pestaña Ajustes también están los **Datos**: rutas de configuración (config de Git, SSH y `hosts.yml` de `gh`) en solo lectura, **Abrir carpeta de configuración**, Exportar/Importar respaldo y **Restaurar valores por defecto** (solo ajustes, con confirmación).

### Acerca

La pestaña **Acerca** muestra el icono, la versión 2.0.0, «Creado por Canopus44» (enlace a GitHub), una descripción, las **Novedades**, **Cómo funciona** en 4 pasos, los **Atajos** con sus teclas y enlaces a Repositorio, Sitio web y Reportar un problema (se abren en el navegador). Pie: «© 2026 Canopus44 · Licencia MIT · Hecho con Blood». Las novedades completas viven en [`CHANGELOG.md`](CHANGELOG.md).

## CLI incluida

El mismo ejecutable es también una CLI: si se pasa cualquier argumento, no abre ventana.

| Comando | Descripción |
|---|---|
| `version` | Muestra la versión. |
| `help` | Ayuda de comandos. |
| `list` | Lista los perfiles guardados. |
| `status` | Perfil activo y estado de sincronización. |
| `preview <perfil>` | Muestra los comandos y el cambio SSH sin aplicar. |
| `use <perfil>` (alias `apply`) | Aplica el perfil. |
| `import` | Importa perfiles detectados en el sistema. |
| `undo` | Restaura el último cambio aplicado. |
| `export-backup` | Exporta `profiles.backup.json`. |
| `import-backup` | Importa `profiles.backup.json`. |

`<perfil>` acepta el nombre exacto (sin distinguir mayúsculas), el id o un prefijo único del id.
Códigos de salida: `0` correcto, `1` error, `2` uso incorrecto o perfil no encontrado.

En Windows el ejecutable es `git-profile-switcher.exe`:

```powershell
git-profile-switcher list
git-profile-switcher preview Trabajo
git-profile-switcher use Trabajo
git-profile-switcher status
git-profile-switcher undo
```

## Instalación

1. Descarga `git-profile-switcher.exe` (o el zip) desde [Releases](https://github.com/Canopus44/git-profile-switcher/releases/latest).
2. Ejecútalo. El binario **no está firmado**, así que SmartScreen puede mostrar una advertencia.

### Compilar con Blood

Requisitos: Blood 0.0.26, LLVM (`clang` + `lld-link`), Visual Studio Build Tools con workload C++ y Windows SDK.

```powershell
git clone https://github.com/Canopus44/git-profile-switcher
cd git-profile-switcher
blood test
blood build gitprofileswitcher.main -o git-profile-switcher.exe
```

Pruebas:

```powershell
blood check
blood lint
blood test
pwsh -File scripts/functional-test.ps1   # E2E funcional (93 checks)
```

`blood test` ejecuta las pruebas unitarias (`*_tests.blood`). `functional-test.ps1` construye el exe, monta un sandbox con `git`, `ssh` y `gh` falsos y valida import, use, preview, status, drift, undo, backups y un smoke de la ventana.

## Datos y configuración

| Ruta | Contenido |
|---|---|
| `%APPDATA%\GitProfileSwitcher\profiles.json` | Perfiles. JSON camelCase, compatible con v1.x; `signingKey`, `defaultBranch` y `extraConfig` son opcionales. |
| `%APPDATA%\GitProfileSwitcher\settings.json` | Ajustes de la interfaz (tema, movimiento, confirmación, auto-importación, avanzados). |
| `%APPDATA%\GitProfileSwitcher\undo.json` | Snapshot para deshacer. |
| `%APPDATA%\GitProfileSwitcher\profiles.backup.json` | Respaldo exportado. |
| `%USERPROFILE%\.ssh\config` | Bloque SSH gestionado. |
| `%APPDATA%\GitHub CLI\hosts.yml` | Solo lectura de nombres de usuario de `gh`. |

## Requisitos

- Windows 10/11 x64.
- `git` en PATH (obligatorio).
- `gh` opcional: si falta o falla, se reporta un Warning y el perfil se aplica igual.
- Estado del toolchain: Blood 0.0.26 es **pre-alpha**; `pkg/ui` en Windows es experimental.

## Arquitectura

| Archivo | Responsabilidad |
|---|---|
| `model.blood` | `Profile`, `ConfigPair` y validación. |
| `store.blood` | Rutas y carga/guardado atómico. |
| `settings.blood` | Ajustes persistentes (`settings.json`): carga, guardado y normalización. |
| `sshcfg.blood` | Bloque gestionado en `~/.ssh/config` y detección de conflictos. |
| `scanner.blood` | Detección en `~/.gitconfig`, `includeIf`, llaves SSH y `gh`. |
| `importmerge.blood` | Mezcla de perfiles importados con los existentes. |
| `gitops.blood` | Procesos `git`/`gh`, aplicar, previsualizar y drift. |
| `undo.blood` | Snapshot y restauración del último cambio. |
| `backup.blood` | Exportar e importar respaldo. |
| `cli.blood` | Comandos de la CLI. |
| `main.blood` | Punto de entrada (GUI o CLI según argumentos). |
| `ui_state.blood`, `ui_draw.blood`, `ui_update.blood` | Estado, dibujo y eventos de la interfaz. |
| `*_tests.blood` | Pruebas unitarias. |
| `scripts/functional-test.ps1`, `tests/functional/fake_gh.blood` | Pruebas funcionales E2E y dobles de prueba. |
| `site/` | Landing page para GitHub Pages (identidad Cream & Ink). |
| `CHANGELOG.md` | Novedades por versión (Keep a Changelog / SemVer). |
| `.github/workflows/{build,pages}.yml` | CI de compilación y despliegue de Pages. |

## Limitaciones conocidas

- Sin icono en la bandeja del sistema ni minimizar a bandeja (`pkg/ui` en Windows no lo soporta).
- Sin diálogo nativo de archivos: las rutas se pegan a mano (`ui.desktop` no enlaza en Windows con Blood 0.0.26).
- Los enlaces externos (Acerca y Ajustes) se abren con el navegador o el Explorador del sistema; si el sistema no puede abrirlos, se muestra la URL en un reporte para copiarla.
- No lee ni guarda tokens de GitHub.
- Cambia la configuración **global** de Git; los `includeIf` del usuario tienen prioridad sobre ella.
- `gh` es opcional; sin él, los pasos asociados se reportan como Warning.
- El ejecutable no está firmado.
- Linux y macOS no están empaquetados en esta versión; la interfaz está pensada para Windows x64.

## Licencia

MIT © 2026 Canopus44. Hecho con Blood.
