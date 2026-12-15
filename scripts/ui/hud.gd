extends CanvasLayer
class_name GameHUD

signal toggle_ai_requested
signal close_road_requested
signal dispatch_requested
signal pump_requested
signal evac_requested
signal waste_requested
signal water_requested
signal apply_advice_requested
signal speed_requested
signal help_requested
signal pause_requested
signal restart_requested
signal storm_requested
signal fullscreen_requested
signal mute_requested
signal zone_badge_clicked(zone_id: String)

const COLOR_LOW := Color("#3b9a68")
const COLOR_MODERATE := Color("#d49a2a")
const COLOR_HIGH := Color("#d96b27")
const COLOR_CRITICAL := Color("#d64545")
const COLOR_WATER := Color("#3b82a6")
const COLOR_WASTE := Color("#8f7a4b")
const COLOR_NEUTRAL := Color("#7c8794")
const COLOR_SURFACE := Color("#14181d")
const COLOR_BORDER := Color("#2b333c")
const COLOR_TEXT := Color("#eef1f4")
const COLOR_SECONDARY := Color("#9aa4b0")

@onready var zone_badges_layer: Control = $ZoneBadges

@onready var mission_label: Label = $TopBar/TopRow/MissionBlock/MissionLabel
@onready var mission_progress: ProgressBar = $TopBar/TopRow/MissionBlock/MissionProgress
@onready var weather_label: Label = $TopBar/TopRow/WeatherPill/WeatherLabel
@onready var weather_pill: PanelContainer = $TopBar/TopRow/WeatherPill
@onready var forecast_sub: Label = $TopBar/TopRow/ForecastSub
@onready var water_label: Label = $TopBar/TopRow/WaterBlock/WaterLabel
@onready var water_gauge: ProgressBar = $TopBar/TopRow/WaterBlock/WaterGauge
@onready var supply_label: Label = $TopBar/TopRow/SupplyBlock/SupplyLabel
@onready var supply_gauge: ProgressBar = $TopBar/TopRow/SupplyBlock/SupplyGauge
@onready var shelter_label: Label = $TopBar/TopRow/ShelterBlock/ShelterLabel
@onready var shelter_gauge: ProgressBar = $TopBar/TopRow/ShelterBlock/ShelterGauge
@onready var alert_badge: PanelContainer = $TopBar/TopRow/AlertBadge
@onready var alert_label: Label = $TopBar/TopRow/AlertBadge/AlertLabel
@onready var ai_pill: PanelContainer = $TopBar/TopRow/AIPill
@onready var ai_dot: Label = $TopBar/TopRow/AIPill/AIRow/AIDot
@onready var ai_label: Label = $TopBar/TopRow/AIPill/AIRow/AILabel
@onready var alert_banner: PanelContainer = $AlertBanner
@onready var alert_banner_text: Label = $AlertBanner/AlertText

@onready var zone_panel: PanelContainer = $ZonePanel
@onready var zone_badge: Label = $ZonePanel/ZoneBody/ZoneHeader/ZoneBadge
@onready var zone_name: Label = $ZonePanel/ZoneBody/ZoneHeader/ZoneName
@onready var empty_block: VBoxContainer = $ZonePanel/ZoneBody/EmptyBlock
@onready var city_stats_label: Label = $ZonePanel/ZoneBody/EmptyBlock/CityStatsLabel
@onready var detail_block: VBoxContainer = $ZonePanel/ZoneBody/DetailBlock
@onready var risk_value: Label = $ZonePanel/ZoneBody/DetailBlock/RiskRow/RiskValue
@onready var risk_gauge: ProgressBar = $ZonePanel/ZoneBody/DetailBlock/RiskGauge
@onready var risk_class_label: Label = $ZonePanel/ZoneBody/DetailBlock/StatsGrid/RiskClassLabel
@onready var water_depth_label: Label = $ZonePanel/ZoneBody/DetailBlock/StatsGrid/WaterDepthLabel
@onready var drainage_label: Label = $ZonePanel/ZoneBody/DetailBlock/StatsGrid/DrainageLabel
@onready var elevation_label: Label = $ZonePanel/ZoneBody/DetailBlock/StatsGrid/ElevationLabel
@onready var waste_label: Label = $ZonePanel/ZoneBody/DetailBlock/StatsGrid/WasteLabel
@onready var supply_zone_label: Label = $ZonePanel/ZoneBody/DetailBlock/StatsGrid/SupplyLabel
@onready var road_status_label: Label = $ZonePanel/ZoneBody/DetailBlock/StatsGrid/RoadStatusLabel
@onready var incident_label: Label = $ZonePanel/ZoneBody/DetailBlock/StatsGrid/IncidentLabel
@onready var flood_eta_label: Label = $ZonePanel/ZoneBody/DetailBlock/FloodEtaLabel
@onready var ai_action_label: Label = $ZonePanel/ZoneBody/DetailBlock/AIActionLabel
@onready var button_close_road_card: Button = $ZonePanel/ZoneBody/DetailBlock/ZoneButtons/BtnCloseRoad
@onready var button_dispatch_card: Button = $ZonePanel/ZoneBody/DetailBlock/ZoneButtons/BtnDispatch
@onready var button_pump_card: Button = $ZonePanel/ZoneBody/DetailBlock/ZoneButtons/BtnPumpCard
@onready var button_evac_card: Button = $ZonePanel/ZoneBody/DetailBlock/ZoneButtons/BtnEvacCard
@onready var button_waste_card: Button = $ZonePanel/ZoneBody/DetailBlock/ZoneButtons/BtnWasteCard
@onready var button_water_card: Button = $ZonePanel/ZoneBody/DetailBlock/ZoneButtons/BtnWaterCard

@onready var incident_list: RichTextLabel = $IncidentPanel/IncidentBody/IncidentList
@onready var forecast_list: RichTextLabel = $IncidentPanel/IncidentBody/ForecastList
@onready var advisor_text: Label = $IncidentPanel/IncidentBody/AdvisorText
@onready var button_apply_advice: Button = $IncidentPanel/IncidentBody/AdvisorHeader/BtnApplyAdvice

@onready var res_chip_label: Label = $BottomBar/ControlRow/ChargesGroup/ResChip/Label
@onready var pump_chip_label: Label = $BottomBar/ControlRow/ChargesGroup/PumpChip/Label
@onready var waste_chip_label: Label = $BottomBar/ControlRow/ChargesGroup/WasteChip/Label
@onready var tanker_chip_label: Label = $BottomBar/ControlRow/ChargesGroup/TankerChip/Label

@onready var button_storm: Button = $BottomBar/ControlRow/BtnStorm
@onready var button_toggle_ai: Button = $BottomBar/ControlRow/BtnToggleAI
@onready var button_close_road: Button = $BottomBar/ControlRow/BtnCloseRoad
@onready var button_dispatch: Button = $BottomBar/ControlRow/BtnDispatch
@onready var button_pump: Button = $BottomBar/ControlRow/BtnPump
@onready var button_evac: Button = $BottomBar/ControlRow/BtnEvac
@onready var button_waste: Button = $BottomBar/ControlRow/BtnWaste
@onready var button_water: Button = $BottomBar/ControlRow/BtnWater
@onready var button_speed: Button = $BottomBar/ControlRow/BtnSpeed
@onready var button_help: Button = $BottomBar/ControlRow/BtnHelp
@onready var button_pause: Button = $BottomBar/ControlRow/BtnPause
@onready var button_restart_bar: Button = $BottomBar/ControlRow/BtnRestart
@onready var button_mute: Button = $BottomBar/ControlRow/BtnMute
@onready var button_fullscreen: Button = $BottomBar/ControlRow/BtnFullscreen

@onready var help_overlay: Control = $HelpOverlay
@onready var button_close_help: Button = $HelpOverlay/HelpPanel/HelpBody/BtnCloseHelp

@onready var end_screen: Control = $EndScreen
@onready var grade_label: Label = $EndScreen/SummaryPanel/SummaryBody/GradeLabel
@onready var end_summary: Label = $EndScreen/SummaryPanel/SummaryBody/Summary
@onready var button_restart: Button = $EndScreen/SummaryPanel/SummaryBody/BtnRestart

@onready var vignette_nodes: Array[ColorRect] = [
	$Vignette/Top, $Vignette/Bottom, $Vignette/Left, $Vignette/Right,
]

var _pulse: float = 0.0
var _alert_level_text: String = "Low"
var _vignette: float = 0.0
var _last_alert_text: String = ""
var _zone_badges: Dictionary = {}
var _ui_font: Font


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Segoe UI", "Inter", "Arial", "sans-serif"])
	_ui_font = sf

	button_toggle_ai.pressed.connect(func(): toggle_ai_requested.emit())
	button_close_road.pressed.connect(func(): close_road_requested.emit())
	button_close_road_card.pressed.connect(func(): close_road_requested.emit())
	button_dispatch.pressed.connect(func(): dispatch_requested.emit())
	button_dispatch_card.pressed.connect(func(): dispatch_requested.emit())
	button_pump.pressed.connect(func(): pump_requested.emit())
	button_pump_card.pressed.connect(func(): pump_requested.emit())
	button_evac.pressed.connect(func(): evac_requested.emit())
	button_evac_card.pressed.connect(func(): evac_requested.emit())
	button_waste.pressed.connect(func(): waste_requested.emit())
	button_waste_card.pressed.connect(func(): waste_requested.emit())
	button_water.pressed.connect(func(): water_requested.emit())
	button_water_card.pressed.connect(func(): water_requested.emit())
	button_apply_advice.pressed.connect(func(): apply_advice_requested.emit())
	button_speed.pressed.connect(func(): speed_requested.emit())
	button_help.pressed.connect(func(): help_requested.emit())
	button_close_help.pressed.connect(func(): help_requested.emit())
	button_pause.pressed.connect(func(): pause_requested.emit())
	button_restart_bar.pressed.connect(func(): restart_requested.emit())
	button_restart.pressed.connect(func(): restart_requested.emit())
	button_storm.pressed.connect(func(): storm_requested.emit())
	button_fullscreen.pressed.connect(func(): fullscreen_requested.emit())
	button_mute.pressed.connect(func(): mute_requested.emit())

	_apply_bar_fill(mission_progress, Color("#8b98a6"))
	_apply_bar_fill(water_gauge, COLOR_WATER)
	_apply_bar_fill(supply_gauge, COLOR_LOW)
	_apply_bar_fill(shelter_gauge, COLOR_LOW)

	end_screen.visible = false
	help_overlay.visible = false
	alert_banner.visible = false
	set_alert_level("Low")
	set_zone_empty()
	set_incidents("No active incidents")
	set_forecast("All zones stable")
	set_advisor("Monitoring all zones", false)
	set_charges(3, 2, 3, 2)
	set_shelter_stats(0, 18)
	set_city_supply(92.0)
	set_vignette(0.0)


func _process(delta: float) -> void:
	_pulse += delta
	if _alert_level_text.to_upper() == "CRITICAL":
		var pulse := 0.72 + 0.28 * sin(_pulse * 5.0)
		alert_label.modulate = Color(1, 1, 1, pulse)
	else:
		alert_label.modulate = Color(1, 1, 1, 1)
	for rect in vignette_nodes:
		var target := Color(0.84, 0.27, 0.27, _vignette)
		rect.color = rect.color.lerp(target, delta * 5.0)


func update_zone_badges(zones: Array, cam: Camera3D, ai_enabled: bool,
		selected_id: String, hovered_id: String, zone_manager: ZoneManager) -> void:
	if cam == null or zone_badges_layer == null:
		return
	for zone in zones:
		var zid := String(zone.zone_id)
		var badge := _zone_badges.get(zid) as PanelContainer
		if badge == null:
			badge = _create_zone_badge(zid)
			zone_badges_layer.add_child(badge)
			_zone_badges[zid] = badge

		var world_anchor: Vector3 = zone.world_position + Vector3(0.0, 2.1, 0.0)
		if cam.is_position_behind(world_anchor):
			badge.visible = false
			continue
		badge.visible = true

		var screen_pos := cam.unproject_position(world_anchor)
		var color := zone_manager.color_for_zone(zone)
		var selected := zid == selected_id
		var hovered := zid == hovered_id

		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.078, 0.094, 0.114, 0.96 if selected else 0.91)
		style.border_color = COLOR_TEXT if selected else (COLOR_SECONDARY if hovered else COLOR_BORDER)
		style.set_border_width_all(1)
		style.set_corner_radius_all(5)
		style.content_margin_left = 6.0
		style.content_margin_right = 6.0
		style.content_margin_top = 2.0
		style.content_margin_bottom = 2.0
		badge.add_theme_stylebox_override("panel", style)

		var dot := badge.get_node("Row/Dot") as Label
		var code := badge.get_node("Row/Code") as Label
		var tag := badge.get_node("Row/Tag") as Label
		dot.add_theme_color_override("font_color", color)
		code.text = zid
		code.add_theme_color_override("font_color", COLOR_TEXT)

		if zone.closed_road:
			tag.visible = true
			tag.text = "CLOSED"
			tag.add_theme_color_override("font_color", COLOR_HIGH)
		elif zone.incident_active:
			tag.visible = true
			tag.text = "!"
			tag.add_theme_color_override("font_color", COLOR_CRITICAL)
		elif zone.waste_level >= 70.0:
			tag.visible = true
			tag.text = "WST"
			tag.add_theme_color_override("font_color", COLOR_WASTE)
		elif zone.water_supply < 65.0:
			tag.visible = true
			tag.text = "DRY"
			tag.add_theme_color_override("font_color", COLOR_MODERATE)
		elif zone.pumped:
			tag.visible = true
			tag.text = "PMP"
			tag.add_theme_color_override("font_color", COLOR_WATER)
		elif ai_enabled and zone.risk >= 0.3:
			tag.visible = true
			tag.text = "%d%%" % int(round(zone.risk * 100.0))
			tag.add_theme_color_override("font_color", COLOR_SECONDARY)
		else:
			tag.visible = false

		badge.position = screen_pos - badge.size * 0.5


func _create_zone_badge(zone_id: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "Badge_" + zone_id
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				zone_badge_clicked.emit(zone_id)
	)

	var row := HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	panel.add_child(row)

	var dot := Label.new()
	dot.name = "Dot"
	dot.text = "●"
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.add_theme_font_override("font", _ui_font)
	dot.add_theme_font_size_override("font_size", 9)
	row.add_child(dot)

	var code := Label.new()
	code.name = "Code"
	code.text = zone_id
	code.mouse_filter = Control.MOUSE_FILTER_IGNORE
	code.add_theme_font_override("font", _ui_font)
	code.add_theme_font_size_override("font_size", 10)
	row.add_child(code)

	var tag := Label.new()
	tag.name = "Tag"
	tag.text = ""
	tag.visible = false
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_font_override("font", _ui_font)
	tag.add_theme_font_size_override("font_size", 9)
	row.add_child(tag)

	return panel


func _apply_bar_fill(bar: ProgressBar, col: Color) -> void:
	var fill := StyleBoxFlat.new()
	fill.bg_color = col
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", fill)


func _chip_style_matte(accent_alpha: float = 0.0, accent: Color = COLOR_BORDER) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.106, 0.129, 0.157, 1.0)
	if accent_alpha > 0.0:
		style.bg_color = style.bg_color.lerp(accent, accent_alpha)
	style.border_color = COLOR_BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 7.0
	style.content_margin_right = 7.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	return style


func set_mission_time(minutes: int, seconds: int) -> void:
	mission_label.text = "%02d:%02d" % [minutes, seconds]
	if minutes == 0 and seconds <= 30:
		mission_label.add_theme_color_override("font_color", COLOR_CRITICAL)
		_apply_bar_fill(mission_progress, COLOR_CRITICAL)
	else:
		mission_label.add_theme_color_override("font_color", COLOR_TEXT)
		_apply_bar_fill(mission_progress, Color("#8b98a6"))


func set_mission_progress(value: float) -> void:
	mission_progress.value = clampf(value * 100.0, 0.0, 100.0)


func set_weather(text: String, color: Color = COLOR_TEXT, forecast_text: String = "") -> void:
	weather_label.text = text
	weather_label.add_theme_color_override("font_color", color)
	weather_pill.add_theme_stylebox_override("panel", _chip_style_matte(0.08, color))
	if forecast_sub != null:
		forecast_sub.text = forecast_text


func set_water(level: float) -> void:
	var street_depth := maxf(level, 0.0)
	water_label.text = "Flood %.1f m" % street_depth
	water_label.add_theme_color_override("font_color",
			COLOR_WATER if street_depth > 0.25 else COLOR_TEXT)
	water_gauge.value = clampf(street_depth, 0.0, 3.0)


func set_city_supply(avg_supply: float) -> void:
	supply_label.text = "Supply %d%%" % int(round(avg_supply))
	var col := COLOR_LOW if avg_supply >= 75.0 else (COLOR_MODERATE if avg_supply >= 50.0 else COLOR_CRITICAL)
	supply_label.add_theme_color_override("font_color", COLOR_TEXT if avg_supply >= 75.0 else col)
	_apply_bar_fill(supply_gauge, col)
	supply_gauge.value = clampf(avg_supply, 0.0, 100.0)


func set_shelter_stats(sheltered: int, total: int) -> void:
	shelter_label.text = "Shelter %d/%d" % [sheltered, total]
	shelter_gauge.max_value = float(maxi(total, 1))
	shelter_gauge.value = float(sheltered)


func set_city_systems_summary(avg_drain: float, avg_traffic: float, avg_waste: float, avg_supply: float) -> void:
	if city_stats_label != null:
		city_stats_label.text = "Drainage %d%% · Traffic %d%%\nWaste Load %d%% · Supply %d%%" % [
			int(round(avg_drain)), int(round(avg_traffic)), int(round(avg_waste)), int(round(avg_supply))
		]


func set_speed_label(speed: float) -> void:
	button_speed.text = "[Tab] %dx" % int(round(speed))


func set_help_visible(show_help: bool) -> void:
	help_overlay.visible = show_help


func set_alert_level(text: String) -> void:
	_alert_level_text = text
	alert_label.text = text.capitalize()
	var color := COLOR_LOW
	match text.to_upper():
		"CRITICAL":
			color = COLOR_CRITICAL
		"HIGH":
			color = COLOR_HIGH
		"MODERATE":
			color = COLOR_MODERATE
		_:
			color = COLOR_LOW
	alert_label.add_theme_color_override("font_color", color)
	alert_badge.add_theme_stylebox_override("panel", _chip_style_matte(0.10, color))


func set_ai_status(text: String, online: bool) -> void:
	ai_label.text = text
	var dot_col := COLOR_LOW
	if text.find("Offline") >= 0 or text.find("OFFLINE") >= 0:
		dot_col = COLOR_CRITICAL
	elif not online:
		dot_col = COLOR_MODERATE
	ai_dot.add_theme_color_override("font_color", dot_col)
	ai_label.add_theme_color_override("font_color", COLOR_TEXT)
	ai_pill.add_theme_stylebox_override("panel", _chip_style_matte(0.08 if online else 0.05, dot_col))


func set_alert(text: String) -> void:
	if text == _last_alert_text:
		alert_banner.visible = text != ""
		return
	_last_alert_text = text
	alert_banner_text.text = text
	alert_banner.visible = text != ""
	if text != "":
		alert_banner.position.y = 52.0
		var tween := create_tween()
		tween.tween_property(alert_banner, "position:y", 56.0, 0.14)


func set_zone_empty() -> void:
	zone_badge.text = "ZONE INTEL"
	zone_name.text = ""
	empty_block.visible = true
	detail_block.visible = false
	zone_panel.reset_size()


func set_zone_selected_header(zid: String, area_name: String) -> void:
	empty_block.visible = false
	detail_block.visible = true
	zone_badge.text = zid
	zone_name.text = area_name
	zone_panel.reset_size()


func set_zone_risk(value: float, ai_enabled: bool, fallback: bool) -> void:
	if not ai_enabled:
		risk_value.text = "n/a (AI off)"
		risk_gauge.value = 0.0
		_apply_bar_fill(risk_gauge, COLOR_NEUTRAL)
		return
	var label := "Rule" if fallback else "OpenVINO"
	risk_value.text = "%d%% (%s)" % [int(round(value * 100.0)), label]
	risk_gauge.value = clampf(value * 100.0, 0.0, 100.0)
	var color := COLOR_LOW
	if value >= 0.85:
		color = COLOR_CRITICAL
	elif value >= 0.6:
		color = COLOR_HIGH
	elif value >= 0.3:
		color = COLOR_MODERATE
	_apply_bar_fill(risk_gauge, color)


func set_zone_risk_class(text: String) -> void:
	risk_class_label.text = "Class: " + text


func set_zone_water_depth(value: float) -> void:
	water_depth_label.text = "Depth: %.2f m" % value


func set_zone_drainage(value: float) -> void:
	drainage_label.text = "Drainage: %d%%" % int(round(value * 100.0))


func set_zone_elevation(value: float) -> void:
	elevation_label.text = "Elevation: %d%%" % int(round(value * 100.0))


func set_zone_waste(value: float) -> void:
	waste_label.text = "Waste: %d%%" % int(round(value))
	var col := COLOR_CRITICAL if value >= 75.0 else (COLOR_WASTE if value >= 55.0 else Color("#d6dde5"))
	waste_label.add_theme_color_override("font_color", col)


func set_zone_supply(value: float) -> void:
	supply_zone_label.text = "Supply: %d%%" % int(round(value))
	var col := COLOR_CRITICAL if value < 55.0 else (COLOR_MODERATE if value < 78.0 else COLOR_LOW)
	supply_zone_label.add_theme_color_override("font_color", col)


func set_zone_road(closed: bool) -> void:
	road_status_label.text = "Road: " + ("Closed" if closed else "Open")
	road_status_label.add_theme_color_override("font_color",
			COLOR_HIGH if closed else COLOR_LOW)


func set_zone_incident(text: String) -> void:
	incident_label.text = "Incident: " + text


func set_zone_flood_eta(text: String) -> void:
	flood_eta_label.text = "ETA: " + text


func set_zone_action(text: String) -> void:
	ai_action_label.text = "Action: " + text


func set_incidents(text: String) -> void:
	incident_list.text = text


func set_forecast(text: String) -> void:
	forecast_list.text = text


func set_advisor(text: String, actionable: bool) -> void:
	advisor_text.text = text
	button_apply_advice.disabled = not actionable


func set_charges(res_count: int, pump_count: int, waste_count: int, tanker_count: int) -> void:
	res_chip_label.text = "RES %d" % res_count
	res_chip_label.add_theme_color_override("font_color", COLOR_LOW if res_count > 0 else COLOR_NEUTRAL)
	pump_chip_label.text = "PMP %d" % pump_count
	pump_chip_label.add_theme_color_override("font_color", COLOR_WATER if pump_count > 0 else COLOR_NEUTRAL)
	waste_chip_label.text = "WST %d" % waste_count
	waste_chip_label.add_theme_color_override("font_color", COLOR_WASTE if waste_count > 0 else COLOR_NEUTRAL)
	tanker_chip_label.text = "TNK %d" % tanker_count
	tanker_chip_label.add_theme_color_override("font_color", COLOR_WATER if tanker_count > 0 else COLOR_NEUTRAL)


func set_vignette(amount: float) -> void:
	_vignette = clampf(amount, 0.0, 1.0)


func show_debrief(grade: String, text: String) -> void:
	grade_label.text = grade
	end_summary.text = text
	end_screen.visible = true


func hide_end_screen() -> void:
	end_screen.visible = false
