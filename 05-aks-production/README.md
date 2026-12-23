# 05 · Clúster AKS de producción

Un clúster de Kubernetes en Azure configurado como para producción: API
privada, solo identidades de Entra ID, nodos repartidos en tres zonas con
autoescalado, actualizaciones automáticas en ventanas de mantenimiento y un
registro de contenedores privado.

## Arquitectura

```mermaid
flowchart LR
  admins(["Grupo de administradores<br/>de Entra ID"]) -->|"kubectl con Entra ID"| aks
  subgraph vnet["VNet"]
    subgraph nodes["snet-nodes"]
      aks["AKS<br/>pool de sistema + pool de aplicaciones"]
    end
    subgraph pes["snet-private-endpoints"]
      pe["Punto de conexión privado"]
    end
  end
  aks -->|"AcrPull por la red privada"| pe
  pe --> acr["Azure Container Registry"]
  dns["Zona DNS privada"] -.- pe
  aks -->|"registros y métricas"| law["Log Analytics"]
  ids["Identidades administradas<br/>plano de control y kubelet"] -.- aks
```

## Qué se crea

| Pieza | Configuración |
|---|---|
| Plan del clúster | Standard, con acuerdo de nivel de servicio para la API |
| API de Kubernetes | Privada: no es accesible desde Internet |
| Acceso | Solo Entra ID con Azure RBAC; sin cuentas locales |
| Identidades | Del plano de control y de los nodos, creadas antes que el clúster |
| Nodos del sistema | 3 a 5, uno por zona como mínimo, solo componentes de Kubernetes |
| Nodos de aplicaciones | 3 a 6 en las tres zonas, con autoescalado |
| Discos | Efímeros, con Azure Linux como sistema operativo |
| Red | Azure CNI Overlay con Cilium y directivas de red |
| Actualizaciones | Parches de Kubernetes los domingos y del sistema de los nodos los sábados |
| Seguridad | Directivas de Azure, Workload Identity, secretos de Key Vault, limpieza de imágenes |
| Registros | Container Insights en Log Analytics, con límite diario |
| Registro de contenedores | Premium, privado, redundante entre zonas, sin usuario administrador |

## Por qué así

- **API privada:** nadie puede atacar la API desde Internet. Para
  administrarla sin VPN, `az aks command invoke` ejecuta `kubectl` dentro del
  clúster a través de Azure.
- **Sin cuentas locales:** cada acción en el clúster queda asociada a una
  persona o identidad de Entra ID, y se revoca quitándola del grupo.
- **Identidades creadas antes:** el permiso para descargar del registro y
  para usar la subred existe antes de que arranque el primer nodo, así el
  primer despliegue no falla por una carrera.
- **Nodos del sistema aparte:** una aplicación que consuma toda la memoria no
  puede tumbar el DNS ni los componentes del clúster.

## Lo que queda fuera

Cada uno lleva su motivo en el código:

- Claves de cifrado propias para los discos (exigen Key Vault).
- Cifrado en el host (exige registrar una característica en la suscripción).
- Análisis de vulnerabilidades y cuarentena de imágenes (exigen Microsoft
  Defender for Containers, de pago por nodo).
- Réplica del registro en otra región.

## Desplegar

Es caro y necesita cuota: 6 nodos de 2 y 4 vCPU (unas 18 vCPU), además del
plan Standard. Las suscripciones de prueba suelen tener una cuota de vCPU
menor.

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
terraform plan -out main.tfplan -var admin_group_object_id=<object-id-de-grp-lab-platform-admins>
```

```bash
terraform apply main.tfplan
```

## Usar el clúster

Sin VPN, con `az aks command invoke`:

```bash
az aks command invoke -g rg-aks -n aks-aks --command "kubectl get nodes -o wide"
```

Los nodos deben aparecer repartidos entre las zonas 1, 2 y 3:

```bash
az aks command invoke -g rg-aks -n aks-aks --command "kubectl get nodes -L topology.kubernetes.io/zone"
```

## Destruir

```bash
terraform destroy
```

## Estado

Código validado y probado con un proveedor de Azure simulado. No se ha
desplegado: hace falta una suscripción.
