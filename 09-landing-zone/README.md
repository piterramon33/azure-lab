# 09 · Landing zone de Azure

La base de gobierno sobre la que se colocan las suscripciones: una jerarquía
de grupos de administración, directivas que Azure hace cumplir solas y
permisos dados a grupos en el nivel justo. Una suscripción nueva cumple las
reglas desde el primer día, solo por colocarla en su grupo.

Es una versión reducida de la landing zone de Microsoft (Cloud Adoption
Framework): misma estructura, menos directivas.

## Arquitectura

Dónde se aplica cada directiva:

```mermaid
flowchart TB
  root["alz<br/>solo regiones permitidas · etiqueta obligatoria<br/>auditar discos no administrados"]
  root --> plat["alz-platform"]
  root --> lz["alz-landingzones<br/>almacenamiento solo por HTTPS"]
  root --> sb["alz-sandbox<br/>sin redes híbridas"]
  root --> dec["alz-decommissioned<br/>sin cómputo nuevo"]
  plat --> mgmt["alz-management"]
  plat --> conn["alz-connectivity"]
  plat --> idn["alz-identity"]
  lz --> corp["alz-corp<br/>sin IP públicas"]
  lz --> online["alz-online"]
```

## Jerarquía

```text
alz                          directivas para todo
├── alz-platform             lo compartido por todas las aplicaciones
│   ├── alz-management       registros, monitoreo, copias (proyectos 3 y 8)
│   ├── alz-connectivity     hub, VPN, firewall (proyecto 7)
│   └── alz-identity         identidad
├── alz-landingzones         donde viven las aplicaciones
│   ├── alz-corp             aplicaciones internas
│   └── alz-online           aplicaciones publicadas a Internet
├── alz-sandbox              pruebas
└── alz-decommissioned       suscripciones en retirada
```

## Directivas

Todas son directivas integradas de Azure, verificadas contra el repositorio
oficial `Azure/azure-policy`:

| Dónde | Directiva | Efecto |
|---|---|---|
| Todo | Solo regiones permitidas (East US 2 y Central US) | Rechaza |
| Todo | Grupos de recursos solo en regiones permitidas | Rechaza |
| Todo | Etiqueta `owner` obligatoria en grupos de recursos | Rechaza |
| Todo | VM sin discos administrados | Audita |
| Zonas de aterrizaje | Cuentas de almacenamiento sin HTTPS | Rechaza |
| Corp | IP públicas | Rechaza |
| Pruebas | Pasarelas VPN, ExpressRoute y emparejamientos | Rechaza |
| En retirada | VM, cuentas de almacenamiento e IP públicas nuevas | Rechaza |

Cada directiva que rechaza devuelve un mensaje en español que explica por
qué.

## Permisos

Opcionales: con los object IDs de los grupos del [proyecto 6](../06-entra-id-pim/README.md),
cada grupo recibe un rol en su nivel. Ninguno recibe Owner, que permitiría
repartir permisos a otros.

| Grupo | Dónde | Rol |
|---|---|---|
| `grp-lab-platform-admins` | Plataforma | Contributor |
| `grp-lab-developers` | Zonas de aterrizaje | Contributor |
| `grp-lab-readers` | Todo | Reader |

## Desplegar

Hace falta ser administrador del directorio con acceso elevado a la raíz de
grupos de administración, y una suscripción para que el proveedor se
autentique.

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

Para dar permisos a los grupos del proyecto 6 y colocar una suscripción:

```bash
terraform plan -out main.tfplan -var 'access_groups={developers="<object-id>"}' -var 'subscriptions={corp=["<id-suscripcion>"]}'
```

## Probar que funciona

Con una suscripción en `alz-corp`, crear una IP pública debe fallar con el
mensaje de la directiva:

```bash
az network public-ip create -g <grupo> -n prueba --sku Standard
```

## Destruir

```bash
terraform destroy
```

Las suscripciones vuelven al grupo raíz del directorio.

## Estado

Código validado y probado con un proveedor de Azure simulado. No se ha
desplegado: el proveedor de Terraform necesita una suscripción para
autenticarse, aunque los grupos de administración sean del directorio.
