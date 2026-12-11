# ssh-access

Entra a tu [Herdr](https://herdr.dev) de **Windows desde el celular**, con la app oficial de Herdr, y enciende o apaga ese acceso con un **interruptor** dentro de Herdr.

```
Celular (app Herdr) ──Tailscale──► PC con Windows (servidor SSH) ──► herdr-core ──► tus terminales y agentes
```

> Proyecto de la comunidad, no oficial. Probado en Windows 11 con un celular Android.

## Qué es Tailscale y por qué se usa

[Tailscale](https://tailscale.com) es una red privada entre tus propios dispositivos. Instalas la app en la PC y en el celular, entras con la misma cuenta, y cada uno recibe una dirección fija que empieza con `100.`. Con ella se ven **estén donde estén**, como si compartieran la Wi-Fi.

Hace falta porque desde fuera de casa el celular no puede llegar a tu PC: el router bloquea las conexiones que vienen de internet.

| Opción | Problema |
|---|---|
| IP local (`192.168.x.x`) | Solo funciona dentro de tu Wi-Fi, y el router puede cambiarla |
| Abrir el puerto 22 en el router | Expone tu PC a todo internet. Además, tu IP pública puede cambiar y con algunos proveedores no es posible |
| **Tailscale** | Funciona desde cualquier red, sin tocar el router, cifrado y con dirección fija |

Cada pieza tiene su trabajo:

- **Tailscale** es el camino: lleva el celular hasta la PC.
- **SSH** es la puerta: comprueba la clave del celular y deja entrar.
- **El interruptor** abre o cierra esa puerta. Tailscale puede quedarse encendido.

¿Es obligatorio? No, si solo lo usas en casa: basta la IP local. Para entrar desde la calle o con datos móviles necesitas Tailscale u otra VPN. Es gratis para uso personal.

## Qué incluye

| Archivo | Para qué |
|---|---|
| `scripts/setup-ssh.ps1` | Instala el servidor OpenSSH y Tailscale, y deja SSH cerrado y apagado |
| `scripts/add-key.ps1` | Autoriza la clave pública de tu celular |
| `mods/phone-access/` | El interruptor: encender, apagar, apagado automático y quién está conectado |

## Antes de empezar

- Windows 10 u 11, con una **cuenta de administrador**.
- Herdr app instalada en la PC (incluye `herdr-core`, el comando `hc`).
- La app **Herdr** y la app **Tailscale** en el celular.
- Una cuenta de Tailscale, la misma en la PC y en el celular.

## Paso 1: preparar la PC

En PowerShell:

```powershell
git clone https://github.com/AlexanderPV11/ssh-access.git
cd ssh-access
powershell -ExecutionPolicy Bypass -File .\scripts\setup-ssh.ps1
```

Acepta la ventana de administrador. Puede tardar **varios minutos**, porque Windows descarga el componente por Windows Update.

Si al final dice `REINICIA`, reinicia la PC y **ejecuta el mismo comando otra vez**. Termina cuando dice `FIN OK`.

Lo que deja configurado:

- Solo se entra **con clave**, nunca con contraseña.
- El puerto 22 solo admite tu red local y Tailscale. Con `-SoloTailscale`, solo Tailscale (recomendado si usas Wi-Fi públicas).
- El servicio queda **apagado** y no arranca con Windows.
- Se guarda una copia de la configuración original en `C:\ProgramData\ssh\sshd_config.original`.

## Paso 2: Tailscale

1. En la PC, abre Tailscale y pulsa **Log in**.
2. En el celular, abre Tailscale y entra con **la misma cuenta**.
3. Anota la dirección de la PC (empieza con `100.`):

   ```powershell
   & "C:\Program Files\Tailscale\tailscale.exe" ip -4
   ```

## Paso 3: la app de Herdr en el celular

Agrega tu PC con estos tres datos:

| Campo | Valor |
|---|---|
| Address | La dirección `100.x.x.x` de la PC |
| User | Tu usuario de Windows, tal cual (con espacios si los tiene). Lo ves con `$env:USERNAME` |
| Port | `22` |

La app crea su propia clave SSH. Copia la **clave pública** (empieza con `ssh-ed25519`) y pásala a la PC.

## Paso 4: autorizar el celular

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\add-key.ps1 -Key "ssh-ed25519 AAAA... herdr-mobile"
```

## Paso 5: instalar el interruptor

1. Copia la **carpeta completa** `mods\phone-access` dentro de `%USERPROFILE%\.config\herdr-app\mods\`. Cópiala de una vez: si Herdr ve el mod sin `mod.json`, lo añade como panel a tu layout.

   ```powershell
   Copy-Item -Recurse .\mods\phone-access "$HOME\.config\herdr-app\mods\"
   ```

2. En `%USERPROFILE%\.config\herdr-app\keys.json`, dentro de `global`, añade:

   ```json
   "alt-m": "mod.open:phone-access"
   ```

3. Pulsa **Alt+M**, elige por cuánto tiempo y enciende. Conecta desde el celular.

## Uso del interruptor

| Control | Qué hace |
|---|---|
| Interruptor | Enciende o apaga el servidor SSH. Windows pide permiso de administrador |
| 2 horas / 8 horas / Sin límite | Cuándo apagarse solo |
| Datos para la app | Address, user y port |
| Conectado ahora | Qué dispositivos tienen una conexión abierta |

Al apagarlo se cortan también las conexiones abiertas. La PC tiene que estar encendida y sin suspenderse.

## Seguridad

Quien entre por SSH **controla tu PC y tus agentes**. Por eso:

- Enciéndelo solo cuando lo vayas a usar y deja un apagado automático.
- No actives el acceso con contraseña ni abras el puerto 22 en tu router.
- Si pierdes el celular, borra su línea de `C:\ProgramData\ssh\administrators_authorized_keys` (como administrador) y quítalo de tu cuenta de Tailscale.
- Pega solo la clave **pública**. La privada nunca sale del celular.
- `switch.ps1` se ejecuta como administrador desde una carpeta que tu usuario puede modificar. Revisa los scripts antes de usarlos y no aceptes una ventana de permiso que no hayas provocado.

## Problemas comunes

| Síntoma | Revisa |
|---|---|
| El celular no conecta | Que el interruptor esté encendido y Tailscale activo en los dos con la misma cuenta |
| `Permission denied` | Que ejecutaste `add-key.ps1` con la clave de la app y que el usuario esté escrito igual que en Windows |
| El script se detiene y pide reiniciar | Es normal la primera vez: reinicia y ejecútalo de nuevo |
| El mod muestra «Tailscale sin conexión» | Inicia sesión en Tailscale en la PC |

## Desinstalar

Como administrador:

```powershell
Stop-Service sshd
Remove-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
Remove-Item "$env:ProgramData\ssh\administrators_authorized_keys"
```

Luego borra `mods\phone-access`, la línea de `keys.json` y, si no lo usas para otra cosa, Tailscale.
