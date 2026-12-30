"""Create a disposable x86_64 Godot export exercising the exact Android bridge."""
import os, shutil, sys
from pathlib import Path
import bridge
root=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(root/'tools'))
import lie_runtime_android_build as android
home=Path(sys.argv[1]).resolve()
sdk=Path(os.environ['ANDROID_HOME'])
stage=home/'probe'
stage.mkdir()
shutil.copyfile(root/"lie2/app/icon.svg",stage/"icon.svg")
shutil.copyfile(root/'lie2/app/downloads.gd',stage/'downloads.gd')
shutil.copyfile(root/'lie2/android/test_device.gd',stage/'probe.gd')
(stage/'project.godot').write_text('''config_version=5
[application]
config/name="LIE ZIP probe"
config/icon="res://icon.svg"
run/main_scene="res://main.tscn"
[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
textures/vram_compression/import_etc2_astc=true
limits/opengl/max_lights_per_object=2
limits/opengl/max_renderable_lights=8
''')
(stage/'main.tscn').write_text('''[gd_scene load_steps=2 format=3]
[ext_resource type="Script" path="res://probe.gd" id="1"]
[node name="Probe" type="Node"]
script = ExtResource("1")
''')
dest=home/'template.apk'
proof=bridge.template(sdk,home/'bridge',dest)
preset=android.PRESET.replace('org.lieengine.wallruntime','org.lieengine.zipprobe').replace('arm64-v8a=true','arm64-v8a=false').replace('x86_64=false','x86_64=true')
(stage/'export_presets.cfg').write_text(preset+f'custom_template/debug="{dest}"\n')
apk=home/'probe.apk'
android.export(stage,home/'godot',sdk,home/'debug.keystore',apk)
bridge.verify(apk,proof)
