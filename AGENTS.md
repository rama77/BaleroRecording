# Balero para macOS

## Prioridad al actualizar: conservar los permisos

El 17 de diciembre de 2026, una actualización con firma ad hoc dejó inutilizables los permisos de pantalla y micrófono. Ajustes mostraba un ícono roto y activar el interruptor no resolvía el problema. El registro de `tccd` confirmó que ambos permisos seguían asociados al hash de la versión anterior. El identificador `com.balero.recording` por sí solo no basta.

- Antes de reemplazar la copia de Aplicaciones, ejecutá `./install.sh --check` y leé el resultado. Compilar y probar no requiere instalar.
- Si cambia la identidad, conservá la copia instalada. Buscá la identidad original en el llavero y en la configuración de `build.sh`. Si hace falta migrar, explicá que puede requerir volver a autorizar pantalla, micrófono y cámara. Usá `--allow-identity-change` únicamente cuando el usuario haya autorizado ese cambio. No saltees el instalador con una copia manual.
- Antes de cerrar Balero comprobá que no esté grabando, exportando o transcribiendo. Abrí la copia de `/Applications/Balero.app` para verificar la instalación.
- Si el permiso entra en bucle, comprobá en los registros de `tccd` si aparece `Failed to match existing code requirement` para Balero y qué servicio falla. Seguí la sección de permisos del README. No borres permisos globalmente ni restablezcas servicios que funcionan.
- Al modificar el instalador ejecutá `Tests/InstallTest.sh`. Conservá la prueba que rechaza cambios de identidad sin modificar la app instalada.
