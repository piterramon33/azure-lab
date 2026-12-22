# Reglas de tflint para todos los proyectos. El pipeline lo pasa con --config,
# así que vale igual para cada carpeta que revisa con --recursive.
plugin "terraform" {
  enabled = true
  preset  = "recommended"
}
