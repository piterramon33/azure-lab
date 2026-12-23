# 02 · Sitio estático seguro con Front Door y GitHub Actions

Un sitio estático guardado en Azure Storage y servido al mundo por Azure Front
Door, con HTTPS obligatorio, firewall y cabeceras de seguridad. GitHub Actions
lo publica en cada cambio, sin contraseñas.

## Arquitectura

```mermaid
flowchart LR
  user(["Visitante"]) -->|"HTTPS"| afd["Azure Front Door Standard<br/>cabeceras de seguridad"]
  waf["Política WAF<br/>límite de peticiones por IP"] -.- afd
  afd --> st["Cuenta de almacenamiento<br/>sitio estático"]
  gh["GitHub Actions"] -->|"sube los archivos"| st
  gh -->|"purga la caché"| afd
```

## Qué se crea

| Recurso | Para qué |
|---|---|
| Cuenta de almacenamiento (GZRS) | Guarda los archivos en el contenedor `$web` y los sirve como sitio web |
| Perfil y punto de conexión de Front Door Standard | Entrada global con caché y compresión |
| Grupo de orígenes con sonda HTTPS | Comprueba que la cuenta responde antes de enviarle tráfico |
| Ruta | Redirige HTTP a HTTPS y habla con el origen solo por HTTPS |
| Conjunto de reglas | Añade cinco cabeceras de seguridad a cada respuesta |
| Firewall (WAF) en modo prevención | Bloquea métodos que no sean de lectura y limita las peticiones por IP |
| Dos asignaciones de rol (opcionales) | Dejan publicar a la identidad de GitHub del [proyecto 6](../06-entra-id-pim/README.md) |

## Seguridad de la cuenta de almacenamiento

- Solo HTTPS con TLS 1.2, sin claves compartidas ni usuarios locales: todo
  acceso pasa por Entra ID.
- Ningún contenedor puede hacerse público; el sitio sale por el punto de
  conexión web, que solo expone `$web`.
- Versionado y papelera de 7 días para recuperar archivos borrados o pisados.

## Lo que el plan Standard no permite

Front Door Standard solo llega a orígenes públicos y no incluye los conjuntos
de reglas de firewall administrados por Microsoft. Las dos cosas exigen el
plan Premium, con un coste base mucho mayor. Esos avisos del análisis de
seguridad quedan aceptados en el código, cada uno con su motivo.

## Desplegar la infraestructura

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
terraform plan -out main.tfplan -var deployer_principal_id=<object-id-de-la-identidad-de-github>
```

```bash
terraform apply main.tfplan
```

El object ID de la identidad de GitHub se obtiene en la carpeta del proyecto 6:

```bash
az ad sp list --display-name app-lab-github-actions --query "[0].id" -o tsv
```

Front Door tarda varios minutos en propagar la configuración. Las cuentas de
prueba gratuitas y de estudiante pueden no admitir Front Door.

## Publicar el sitio

El workflow [`static-site.yml`](../.github/workflows/static-site.yml) se
ejecuta en cada cambio de la carpeta `site/`:

1. **Revisar el sitio:** comprueba que existen `index.html` y `404.html` y que
   no hay estilos ni scripts en línea, que la política de contenido bloquearía.
2. **Publicar en Azure:** sube los archivos con Entra ID y vacía la caché de
   Front Door. Se omite hasta que existan estas variables del repositorio:

| Variable | Valor |
|---|---|
| `AZURE_SUBSCRIPTION_ID` | ID de la suscripción |
| `STATIC_SITE_STORAGE_ACCOUNT` | `terraform output -raw storage_account` |
| `STATIC_SITE_RESOURCE_GROUP` | `terraform output -raw resource_group` |
| `STATIC_SITE_FRONTDOOR_PROFILE` | `terraform output -raw frontdoor_profile` |
| `STATIC_SITE_FRONTDOOR_ENDPOINT` | `terraform output -raw frontdoor_endpoint` |

## Probar que funciona

```powershell
curl.exe -sI (terraform output -raw url)
```

Debe responder `200` con las cabeceras `Strict-Transport-Security` y
`Content-Security-Policy`. Con `http://` en lugar de `https://` debe
responder con una redirección.

## Destruir

```bash
terraform destroy
```

## Estado

Código validado y probado con un proveedor de Azure simulado. No se ha
desplegado: hace falta una suscripción.
