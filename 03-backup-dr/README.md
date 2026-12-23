# 03 · Backup y recuperación en una segunda región

Una VM en la región principal con copias diarias en un almacén de Recovery
Services geo-replicado. Si la región principal cae, la VM se restaura en la
región pareja, donde ya esperan una red y una cuenta de almacenamiento de paso.

## Arquitectura

```mermaid
flowchart LR
  subgraph prim["Región principal"]
    vm["VM de la aplicación<br/>subred snet-app con NSG"]
    rsv["Almacén de Recovery Services<br/>geo-redundante"]
    vm -->|"copia diaria"| rsv
  end
  subgraph dr["Región secundaria"]
    stg["Cuenta de almacenamiento<br/>de staging"]
    rest["VNet de recuperación<br/>subred snet-restore con NSG"]
  end
  rsv -->|"restauración entre regiones"| stg
  stg -->|"VM restaurada"| rest
```

## Qué se crea

| Región | Recurso | Para qué |
|---|---|---|
| Principal (East US 2) | VM Linux sin IP pública, de 2 núcleos | La carga de trabajo que se protege |
| Principal | Almacén de Recovery Services | Guarda las copias, replicadas a la región pareja |
| Principal | Política de copia diaria | Retención de 14 diarias, 8 semanales y 12 mensuales |
| Secundaria (Central US) | Red y subred de restauración | Donde se conecta la VM restaurada |
| Secundaria | Cuenta de almacenamiento de paso | Azure Backup deja aquí los datos mientras restaura |

La VM escribe una marca de tiempo cada 10 minutos en
`/var/lib/marca-de-datos.log`. Al restaurar, la última línea dice de qué
momento son los datos recuperados.

## Protección del almacén

- **Geo-replicado con restauración entre regiones:** se puede restaurar en
  la región secundaria sin esperar a que Microsoft declare una caída.
- **Inmutable (Unlocked):** nadie puede borrar puntos de recuperación ni
  acortar su retención antes de tiempo. `Locked` lo haría irreversible.
- **Sin acceso desde redes públicas** y con alertas ante cualquier copia
  fallida.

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
terraform plan -out main.tfplan
```

```bash
terraform apply main.tfplan
```

Las regiones deben ser pareja la una de la otra, que es adonde Azure replica
el almacén. Para cambiarlas: `-var primary_location=westeurope -var
secondary_location=northeurope`.

### Tamaño de la VM

Azure Backup solo protege VM de al menos 2 núcleos y 1 GB de RAM, así que
el código rechaza los tamaños de 1 núcleo. El predeterminado es
`Standard_B2ats_v2`. Si la suscripción no lo ofrece (pasa en las cuentas
gratuitas), usa otro de 2 núcleos x64:

```bash
terraform plan -out main.tfplan -var vm_size=Standard_D2als_v7
```

Para ahorrar, la VM se puede apagar (desasignar) después de la primera
copia: las copias y la restauración siguen funcionando.

## Simulacro de recuperación

1. Lanzar una copia ahora, sin esperar a la programada:

   ```bash
   az backup protection backup-now --resource-group rg-bkp --vault-name rsv-bkp --container-name vm-bkp-app --item-name vm-bkp-app --backup-management-type AzureIaasVM --retain-until 01-01-2030
   ```

2. Ver los puntos de recuperación ya replicados a la región secundaria. La
   réplica tarda horas, así que este paso se hace al día siguiente:

   ```bash
   az backup recoverypoint list --resource-group rg-bkp --vault-name rsv-bkp --container-name vm-bkp-app --item-name vm-bkp-app --backup-management-type AzureIaasVM --use-secondary-region --query "[].name" -o tsv
   ```

3. Restaurar los discos en la región secundaria, con uno de esos puntos:

   ```bash
   az backup restore restore-disks --resource-group rg-bkp --vault-name rsv-bkp --container-name vm-bkp-app --item-name vm-bkp-app --rp-name <punto> --storage-account <terraform output dr_staging_storage_account> --target-resource-group rg-bkp-dr --use-secondary-region
   ```

4. Crear la VM a partir de los discos restaurados en `snet-restore` y
   comprobar la última línea de `/var/lib/marca-de-datos.log`.

## Destruir

La inmutabilidad impide borrar puntos de recuperación. Primero hay que
desactivarla, y después destruir:

```bash
terraform apply -var immutability=Disabled
```

```bash
terraform destroy
```

Aun así, el borrado temporal de Azure Backup conserva los datos 14 días y
puede retrasar la eliminación del almacén.

## Fuera de alcance

- **Azure Site Recovery** (réplica continua de la VM a la otra región, con
  minutos de pérdida en lugar de un día): es la evolución natural de este
  proyecto, con bastantes más piezas.

## Estado

Código validado y probado con un proveedor de Azure simulado. El plan real
contra una suscripción gratuita salió limpio (16 recursos nuevos), pero el
despliegue no llegó a hacerse: la prueba gratuita de 30 días terminó y Azure
deshabilitó la suscripción (`ReadOnlyDisabledSubscription`).

Antes de eso, el plan descubrió un fallo de diseño: el tamaño original
(`Standard_B1s`, 1 núcleo) no se puede proteger con Azure Backup. Ahora el
código rechaza los tamaños de 1 núcleo.
