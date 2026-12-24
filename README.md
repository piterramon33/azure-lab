# Laboratorio de Azure con Terraform

[![Terraform CI](https://github.com/piterramon33/azure-lab/actions/workflows/terraform-ci.yml/badge.svg)](https://github.com/piterramon33/azure-lab/actions/workflows/terraform-ci.yml)
![Terraform](https://img.shields.io/badge/Terraform-1.17-7B42BC?logo=terraform)
![azurerm](https://img.shields.io/badge/azurerm-5.14-0078D4?logo=microsoftazure)

[English version](README.en.md)

Diez proyectos de infraestructura en Azure, cada uno en su carpeta y escrito
con Terraform.

## Estado

| # | Proyecto | Código y pruebas simuladas | Desplegado |
|---|---|---|---|
| 1 | [Web de alta disponibilidad en 3 zonas](01-ha-webapp-zones/README.md) | Sí | Sí, probado y destruido |
| 2 | [Sitio estático seguro (Front Door + GitHub Actions)](02-static-site-frontdoor/README.md) | Sí | No |
| 3 | [Backup y recuperación en una segunda región](03-backup-dr/README.md) | Sí | Plan real limpio; no aplicado |
| 4 | [Red de 2 capas con NSG y Bastion](04-vnet-2tier-bastion/README.md) | Sí | No |
| 5 | [Clúster AKS de producción](05-aks-production/README.md) | Sí | No |
| 6 | [Identidad y acceso con Entra ID y PIM](06-entra-id-pim/README.md) | Sí | Sí, sin PIM |
| 7 | [Red híbrida hub-and-spoke](07-hub-spoke-hybrid/README.md) | Sí | No |
| 8 | [Monitoreo y control de costos](08-monitoring-cost/README.md) | Sí | Sí |
| 9 | [Landing zone de Azure](09-landing-zone/README.md) | Sí | No |
| 10 | [Pipeline de CI para Terraform](10-terraform-cicd/README.md) | Sí | Funcionando en GitHub |

El proyecto 6 está desplegado en un directorio real de Entra ID, que no
necesita suscripción; su parte de PIM no, porque exige licencia P2. El
pipeline del proyecto 10 corre en GitHub Actions e inicia sesión en ese
directorio sin secretos.

Los proyectos 1 y 8 se desplegaron en una suscripción gratuita en diciembre
de 2026, y el 1 se destruyó después de probar la caída de una zona. El 3
llegó a un plan real limpio, pero la prueba gratuita de 30 días terminó antes
de aplicarlo. El resto no se ha desplegado porque necesita una suscripción
de pago (AKS, Azure Firewall, pasarelas VPN y Front Door cuestan más de lo
que permite una cuenta gratuita).

"Pruebas simuladas" significa que el diseño se comprueba con `terraform test`
y un proveedor simulado, sin crear recursos.

## Costo mensual estimado

Lo que costaría cada proyecto encendido todo el mes (730 horas) con sus
valores por defecto, en East US 2 y con precios de pago por uso. No incluye
el tráfico ni los datos que se guarden, que dependen del uso.

| # | Costo al mes | De dónde sale |
|---|---:|---|
| 1 | ~49 USD | 3 VM B1s (23), balanceador Standard (18), IP pública (4), 3 discos (5). Con las VM ARM que se usaron en la prueba gratuita, ~121 |
| 2 | ~35 USD | Tarifa base de Front Door Standard; el almacenamiento del sitio es casi gratis |
| 3 | ~18 USD | VM B2ats_v2 (7), disco (2), protección de Azure Backup (10), más lo que ocupen las copias |
| 4 | ~164 USD | Azure Bastion Basic (139), 2 VM B1s (15), 2 IP públicas (7), 2 discos (3) |
| 5 | ~942 USD | 3 nodos D4ds_v5 (495), 3 nodos D2ds_v5 (247), plano de control Standard (73), discos de los nodos (54), registro Premium (51), balanceador e IP (22), más un punto de conexión privado y los registros |
| 6 | 0 USD | Entra ID no cobra por grupos ni aplicaciones. PIM necesita licencias P2 aparte |
| 7 | ~1230 USD | Azure Firewall Standard (913), 2 pasarelas VPN VpnGw1AZ (307), 3 IP públicas (11) |
| 8 | ~0 USD | Las alertas del registro de actividad, el presupuesto y la alerta de anomalías no se cobran; Log Analytics cobra 2,76 USD por GB y el tope diario de 1 GB limita el gasto a unos 70 USD |
| 9 | 0 USD | Los grupos de administración y las directivas no se cobran |
| 10 | 0 USD | Corre en GitHub Actions |

Precios de la [API pública de precios de Azure](https://learn.microsoft.com/rest/api/cost-management/retail-prices/azure-retail-prices),
consultada el 24 de diciembre de 2026. Por eso los proyectos más caros se
crean, se prueban y se destruyen el mismo día.

## Problemas reales y cómo se resolvieron

Lo que salió al desplegar en una suscripción gratuita de verdad, y que las
pruebas simuladas no podían ver:

| Problema | Causa | Solución |
|---|---|---|
| `NotAvailableForSubscription` al crear las VM del proyecto 1 | La cuenta gratuita no ofrece ningún tamaño x64 de 1 vCPU (B1s, B1ms, B1ls, A1_v2) en seis regiones de EE. UU. | Tamaño ARM `Standard_D1pls_v7` con la imagen ARM de Ubuntu; variable `image_sku` y una comprobación que avisa si se mezcla ARM con la imagen x64 |
| `ZonalAllocationFailed` en la zona 2 | Azure no tenía capacidad en esa zona en ese momento | Ninguna en el código: es justo el fallo para el que existe el diseño en 3 zonas. Con dos zonas el servicio siguió respondiendo, y la prueba de caída pasó |
| El proyecto 3 no podía proteger su VM | Azure Backup solo protege VM de al menos 2 núcleos y 1 GB de RAM; el tamaño original tenía 1 | Validación que rechaza los tamaños de 1 núcleo, con dos pruebas nuevas. Lo descubrió el plan real, antes de aplicar |
| Las escrituras a Azure se cortaban ("connection may have been reset") | Conexiones HTTP/2 reiniciadas en la red local; las lecturas sí funcionaban | Forzar HTTP/1.1 en el proveedor con `GODEBUG=http2client=0` |
| Un apply cortado dejó un recurso creado y marcado para recrear | Terraform no supo si la creación había terminado | Comprobar el recurso en Azure y usar `terraform untaint` en lugar de recrearlo (o `terraform import` si faltaba en el estado) |
| "timeout while waiting for plugin to start" | El proveedor de Azure (unos 280 MB) tardaba más de 60 s en arrancar en un equipo sobrecargado | Arrancar el proveedor aparte y conectar Terraform con `TF_REATTACH_PROVIDERS` |
| `ReadOnlyDisabledSubscription` al aplicar el proyecto 3 | La prueba gratuita de 30 días terminó | Ninguna sin pagar. Los planes y las pruebas de diseño siguen funcionando, porque no dependen de la suscripción |

## Cómo encajan

```text
09 Landing zone ─── directivas y permisos sobre todas las suscripciones
 │
 ├── Plataforma
 │    ├── 08 Monitoreo y costos     (gestión)
 │    ├── 03 Backup y recuperación  (gestión)
 │    └── 07 Hub-and-spoke          (conectividad)
 │
 └── Zonas de aterrizaje
      ├── 01, 04  Aplicaciones en VM
      ├── 02      Sitio estático
      └── 05      Kubernetes

06 Entra ID ─── grupos y la identidad de GitHub que usan los demás
10 Pipeline ─── revisa todo el código en cada cambio
```

## Requisitos

- Terraform 1.9 o superior.
- Azure CLI y una suscripción, solo para desplegar.

## Comprobar sin Azure

Todo el repositorio con un comando, desde la raíz (en Windows, desde Git
Bash). Pasa lo mismo que el pipeline de GitHub; tflint, checkov y gitleaks
solo si están instalados:

```bash
./scripts/check.sh
```

Solo algunos proyectos:

```bash
./scripts/check.sh 03-backup-dr 08-monitoring-cost
```

O a mano, dentro de la carpeta de un proyecto:

```bash
terraform init -backend=false
```

```bash
terraform validate
```

```bash
terraform test
```

## Seguridad

- El estado de Terraform (`*.tfstate`) contiene secretos y está excluido de git.
- No hay credenciales en el repositorio: la clave de la VPN del proyecto 7 y
  los correos de alertas del proyecto 8 se pasan al desplegar.
- Cada aviso del análisis de seguridad que se acepta lleva su motivo escrito
  junto al recurso.
- El pipeline busca secretos en todo el historial de git con gitleaks.
- Dependabot propone cada semana las versiones nuevas de las acciones de
  GitHub y de los proveedores de Terraform, y cada propuesta pasa el pipeline.

## Licencia

[MIT](LICENSE): se puede usar, copiar y modificar citando el origen.
