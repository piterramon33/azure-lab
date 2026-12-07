# 07 · Red híbrida hub-and-spoke

Una topología hub-and-spoke conectada a un centro de datos local por VPN. El
hub concentra lo compartido (la pasarela VPN y el firewall); cada carga de
trabajo vive en su propio spoke, y todo el tráfico entre spokes, hacia el
centro de datos local y hacia Internet pasa por el firewall.

```text
                 Centro de datos local (simulado)
                 192.168.0.0/16 · Central US
                              │
                     túnel IPsec (IKEv2)
                              │
        ┌──────────── Hub 10.100.0.0/16 · East US 2 ────────────┐
        │  Pasarela VPN       Azure Firewall      Servicios       │
        └───────────┬──────────────────────────────┬───────────┘
              emparejamiento                 emparejamiento
                    │                              │
          Spoke app 10.101.0.0/16       Spoke data 10.102.0.0/16
```

## Qué se crea

| Pieza | Para qué |
|---|---|
| Hub con `GatewaySubnet`, `AzureFirewallSubnet` y subred de servicios | Lo compartido por todos los spokes |
| Pasarela VPN del hub (`VpnGw1AZ`) | Entrada desde el centro de datos local, redundante entre zonas |
| Azure Firewall Standard con directiva | Inspecciona todo el tráfico; bloquea direcciones maliciosas conocidas |
| Spokes `app` y `data` | Una red por carga de trabajo, emparejada solo con el hub |
| Tablas de rutas | Envían todo lo que sale de un spoke al firewall |
| Red "local" con su pasarela VPN | Simula una oficina o centro de datos |
| Dos conexiones IPsec | El túnel entre los dos extremos, con clave compartida |

## Reglas del firewall

Todo lo que no está aquí se bloquea:

| Origen | Destino | Puertos |
|---|---|---|
| Spoke `app` | Spoke `data` | TCP 5432 |
| Centro de datos local | Spoke `app` | TCP 443 y 22 |
| Los dos spokes | `*.ubuntu.com`, `*.canonical.com` | HTTP y HTTPS |

Los spokes no se emparejan entre sí: para hablar, pasan por el firewall. Las
rutas aprendidas por la VPN están desactivadas en los spokes para que el
tráfico hacia el centro de datos local no se salte el firewall.

## Por qué el centro de datos local es otra red de Azure

Sin un router físico, se simula con otra red virtual en otra región con su
propia pasarela. Para el hub es idéntico a una oficina: una IP pública, unos
rangos y una clave compartida. Con un router real, basta con cambiar la IP y
los rangos de `azurerm_local_network_gateway.onprem` y quitar `onprem.tf`.

## Desplegar

Es el proyecto más caro y lento del laboratorio: dos pasarelas VPN (unos 30
minutos cada una) y Azure Firewall se cobran por hora. Con
`-var enable_firewall=false` se omite el firewall.

La clave del túnel no se guarda en el repositorio. Se pasa como variable de
entorno en la misma ventana de PowerShell:

```powershell
$env:TF_VAR_vpn_shared_key = -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 40 | ForEach-Object { [char]$_ })
```

```bash
az login
```

```powershell
$env:ARM_SUBSCRIPTION_ID = az account show --query id -o tsv
```

```bash
terraform init
```

```bash
terraform plan -out main.tfplan
```

```bash
terraform apply main.tfplan
```

## Probar que funciona

1. Estado del túnel (debe decir `Connected`, unos minutos después del
   despliegue):

   ```bash
   az network vpn-connection show -g rg-net-hub -n cn-net-hub-to-onprem --query connectionStatus -o tsv
   ```

2. Rutas efectivas de una VM en un spoke: `0.0.0.0/0` y `192.168.0.0/16`
   deben ir a la IP del firewall (`terraform output firewall_private_ip`):

   ```bash
   az network nic show-effective-route-table -g <grupo> -n <nic> -o table
   ```

## Destruir

```bash
terraform destroy
```

## Estado

Código validado y probado con un proveedor de Azure simulado. No se ha
desplegado: hace falta una suscripción.
