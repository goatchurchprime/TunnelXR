extends Panel

@onready var _sun: DirectionalLight3D = $"/root/Main/WorldFrame/CaveEnvironment/Sun"
@onready var _torch: SpotLight3D = $"/root/Main/XRSystem/XROrigin3D/XRCamera3D/Headtorch"
@onready var _initial := Vector3(_sun.light_energy, _sun.rotation_degrees.y, -_sun.rotation_degrees.x)

func _ready() -> void:
	%Headtorch.set_value_no_signal(_torch.light_energy)
	# Godot uses the cone half-angle. Keep the slider in diameter units and display the radius.
	%SpotDiameter.set_value_no_signal(2.0 * tan(deg_to_rad(_torch.spot_angle)))
	_reset()
	for slider in [%Brightness, %Headtorch, %SpotDiameter, %Azimuth, %Elevation]:
		slider.value_changed.connect(_apply)
	%Reset.pressed.connect(_reset)

func _reset() -> void:
	%Brightness.set_value_no_signal(_initial.x)
	%Azimuth.set_value_no_signal(_initial.y)
	%Elevation.set_value_no_signal(_initial.z)
	_apply()

func _apply(_value := 0.0) -> void:
	_torch.light_energy = %Headtorch.value
	_torch.spot_angle = rad_to_deg(atan(%SpotDiameter.value * 0.5))
	%SpotDiameterText.text = "Radius at 1 m     %.2f m" % (%SpotDiameter.value * 0.5)
	_sun.light_energy = %Brightness.value
	_sun.rotation_degrees = Vector3(-%Elevation.value, %Azimuth.value, 0)
	%HeadtorchText.text = "Headtorch     %.1f" % %Headtorch.value
	%BrightnessText.text = "Sun brightness     %.1f" % %Brightness.value
	%AzimuthText.text = "Azimuth     %d°" % %Azimuth.value
	%ElevationText.text = "Elevation     %d°" % %Elevation.value
