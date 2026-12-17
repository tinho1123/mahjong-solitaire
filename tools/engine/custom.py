# Perfil do motor enxuto do Jade Lantern (Godot 4.5.1).
# Só entra o que o jogo usa: 3D com OpenGL (gl_compatibility), GDScript,
# fontes (freetype + text server simples) e áudio WAV gerado em código.
# Sem física, navegação, XR, rede, Vulkan nem importadores do editor.

optimize = "size"
lto = "full"
deprecated = "no"
debug_symbols = "no"

vulkan = "no"
openxr = "no"
disable_xr = "yes"
disable_physics_2d = "yes"
disable_physics_3d = "yes"
disable_navigation_2d = "yes"
disable_navigation_3d = "yes"

modules_enabled_by_default = "no"
module_gdscript_enabled = "yes"
module_freetype_enabled = "yes"
module_text_server_fb_enabled = "yes"
module_jsonrpc_enabled = "no"
