extends Area2D

var is_used: bool = false # [核心] 确保只能加一次分
var player_ref: CharacterBody2D = null

func _ready():
	# 信号连接：检测玩家
	body_entered.connect(func(body): if body.is_in_group("player"): player_ref = body)
	body_exited.connect(func(body): 
		if body == player_ref:
			player_ref.is_interacting_with_computer = false
			player_ref.interaction_hold_time = 0.0
			player_ref = null
	)

func _process(delta):
	if is_used or player_ref == null: return

	# [修改为右键检测] MOUSE_BUTTON_RIGHT
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not player_ref.is_mask_equipped:
		player_ref.is_interacting_with_computer = true
		player_ref.interaction_hold_time += delta
		
		# 满 1 秒加分
		if player_ref.interaction_hold_time >= 1.0:
			perform_one_time_score()
	else:
		# 松开右键重置
		if player_ref:
			player_ref.is_interacting_with_computer = false
			player_ref.interaction_hold_time = 0.0

func perform_one_time_score():
	is_used = true # 锁定，这台电脑废了
	player_ref.is_interacting_with_computer = false
	player_ref.interaction_hold_time = 0.0
	
	# 寻找 UI 加分
	var ui = get_tree().current_scene.find_child("UI", true, false)
	if ui and ui.has_method("add_score"):
		ui.add_score(1)
	
	# 变暗反馈
	modulate = Color(0.3, 0.3, 0.3)
	print("右键互动成功，得分+1")
