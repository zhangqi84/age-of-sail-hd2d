# 验收：ACC-X-DEVICE（DEC-DESKTOP-QUALITY，2026-10-26 用户批准的桌面默认画质）
extends GutTest


func test_height_up_to_1200_defaults_high() -> void:
	var discrete: RenderingDevice.DeviceType = RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
	assert_eq(DesktopPlatformServices.tier_for(1080, discrete), DesktopPlatformServices.TIER_HIGH)
	assert_eq(DesktopPlatformServices.tier_for(1200, discrete), DesktopPlatformServices.TIER_HIGH)


func test_height_above_1200_defaults_medium() -> void:
	var integrated: RenderingDevice.DeviceType = RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
	assert_eq(
		DesktopPlatformServices.tier_for(1201, integrated), DesktopPlatformServices.TIER_MEDIUM
	)
	assert_eq(
		DesktopPlatformServices.tier_for(1440, integrated), DesktopPlatformServices.TIER_MEDIUM
	)


func test_virtual_and_software_gpu_default_low() -> void:
	var virtual: RenderingDevice.DeviceType = RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU
	var cpu: RenderingDevice.DeviceType = RenderingDevice.DEVICE_TYPE_CPU
	assert_eq(DesktopPlatformServices.tier_for(1080, virtual), DesktopPlatformServices.TIER_LOW)
	assert_eq(DesktopPlatformServices.tier_for(800, cpu), DesktopPlatformServices.TIER_LOW)


func test_headless_keeps_high() -> void:
	assert_eq(DesktopPlatformServices.new().device_tier(), DesktopPlatformServices.TIER_HIGH)
