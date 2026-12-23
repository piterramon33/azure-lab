# 08 · Monitoreo y control de costos

La vigilancia básica de una suscripción: toda su actividad registrada en un
solo sitio, alertas cuando algo se rompe o alguien toca permisos, y avisos
antes de que la factura se pase del presupuesto.

## Arquitectura

```mermaid
flowchart LR
  act["Registro de actividad<br/>de la suscripción"] -->|"configuración de diagnóstico"| law["Log Analytics"]
  act --> alerts["Alertas del registro de actividad:<br/>estado del servicio y de los recursos,<br/>asignación de roles, borrado de grupos"]
  cpu["Alerta de métrica<br/>CPU de las VM"]
  budget["Presupuesto mensual<br/>20 USD"]
  anomaly["Alerta de anomalía<br/>de costos"]
  alerts --> ag["Grupo de acciones ops"]
  cpu --> ag
  budget --> ag
  ag -->|"correo"| ops(["Operaciones"])
  anomaly -->|"correo"| ops
```

## Qué se crea

| Recurso | Para qué |
|---|---|
| Área de trabajo de Log Analytics | Guarda el registro de actividad, con límite diario de 1 GB y 30 días de retención |
| Configuración de diagnóstico de la suscripción | Envía allí toda la actividad: quién cambió qué y cuándo |
| Grupo de acciones | Avisa siempre a los propietarios y, si se indican, a correos concretos |
| Alerta de salud de los servicios | Incidencias, mantenimientos y avisos de seguridad de Azure en las regiones usadas |
| Alerta de salud de los recursos | Un recurso pasa a degradado o no disponible |
| Alerta de asignación de roles | Alguien da permisos sobre la suscripción |
| Alerta de borrado de grupos de recursos | Se elimina un grupo de recursos entero |
| Alerta de CPU | Cualquier VM por encima del 85 % durante 15 minutos |
| Presupuesto mensual | Avisos al 50 % y al 80 % del gasto real, y al 100 % del gasto previsto |
| Alerta de anomalías de costo | Gastos fuera de lo habitual, aunque no se llegue al presupuesto |

## Control de costos del propio monitoreo

Un área de trabajo de registros puede acabar costando más que lo que
vigila. Por eso tiene un límite diario de ingesta: si se supera, deja de
recoger datos hasta el día siguiente en lugar de seguir facturando.

## Desplegar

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
terraform plan -out main.tfplan -var 'alert_emails=["tu-correo@ejemplo.com"]' -var monthly_budget=20
```

```bash
terraform apply main.tfplan
```

Los correos se pasan al desplegar y no se guardan en el repositorio. Sin
correos, solo avisa a los propietarios de la suscripción y no se crea la
alerta de anomalías, que solo admite correos.

El presupuesto empieza el día 1 del mes indicado en `budget_start_date`;
Azure no admite crearlo con un mes pasado.

## Probar que funciona

1. Comprobar que llega la actividad (tarda unos minutos):

   ```bash
   az monitor log-analytics query --workspace $(az monitor log-analytics workspace show -g rg-mon -n log-mon --query customerId -o tsv) --analytics-query "AzureActivity | summarize count() by CategoryValue" -o table
   ```

2. Crear y borrar un grupo de recursos vacío: debe llegar la alerta de
   borrado.

   ```bash
   az group create -n rg-prueba-alerta -l eastus2
   ```

   ```bash
   az group delete -n rg-prueba-alerta --yes
   ```

## Destruir

```bash
terraform destroy
```

## Estado

Código validado y probado con un proveedor de Azure simulado, y desplegado
en una suscripción gratuita en diciembre de 2026: el área de trabajo, el
grupo de acciones, las alertas, la configuración de diagnóstico y el
presupuesto mensual de 20 USD quedaron creados y comprobados en Azure.

Durante el despliegue, las peticiones de escritura se cortaban por HTTP/2
("connection may have been reset"). Forzar HTTP/1.1 en el proveedor
(`GODEBUG=http2client=0`) lo resolvió. El recurso que quedó a medias se
recuperó con `terraform untaint` en lugar de recrearlo.
