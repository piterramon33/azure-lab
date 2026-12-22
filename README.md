# Laboratorio de Azure con Terraform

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

## Comprobar un proyecto sin Azure

Dentro de la carpeta del proyecto:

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
