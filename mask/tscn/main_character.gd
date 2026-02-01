extends CharacterBody2D

# --- 1. 原有配置 ---
@export var move_speed: float = 40
@export var animator: AnimatedSprite2D
@export var visual: Node2D 

# --- [新增] 面具系统配置 ---
@export_group("Mask System")
@export var mask_texture_side: Texture2D 
@export var mask_texture_down: Texture2D 
@export var mask_offset_side: Vector2 = Vector2(0, -5) 
@export var mask_offset_down: Vector2 = Vector2(0, 0)

# --- 2. 内部变量 ---
var current_mask_color: String = "none"
var last_direction: String = "d"

# 长按相关的变量
var is_mask_equipped: bool = false
var hold_time: float = 0.0
var hold_threshold: float = 1.0 

# --- [新增] 刺杀系统变量 ---
var target_enemy: Node2D = null # 当前背后可刺杀的敌人
var kill_hold_time: float = 0.0
var kill_threshold: float = 1.0 # 需要按住 1 秒

# [标注新增] 电脑互动状态锁：由电脑脚本控制
var is_interacting_with_computer: bool = false 
# [标注新增] 专门给右键互动的计时器
var interaction_hold_time: float = 0.0

# 获取节点
@onready var mask_sprite: Sprite2D = $VisualRoot2/MaskSprite
@onready var progress_bar: TextureProgressBar = $HoldProgressBar

func _ready() -> void:
	add_to_group("player")
	progress_bar.visible = false
	update_mask_visual()

func _physics_process(delta: float) -> void:
	# 1. 处理长按逻辑
	handle_mask_input(delta)
	
	# --- 2. 刺杀逻辑 ---
	handle_assassination(delta)
	
	# 3. 更新面具位置
	if is_mask_equipped:
		update_mask_visual()
	
	# --- [修改] 禁止移动逻辑 ---
	# 定义一个临时的布尔值，判断当前是否正在进行有效的刺杀尝试
	# 条件：有目标 + 按左键 + 【没戴面具】
	# --- [标注修改] 禁止移动逻辑 ---
	var is_trying_to_kill = target_enemy and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not is_mask_equipped
	
	# 新增判定：按住右键 + 没戴面具 + 正在跟电脑互动
	var is_using_computer = is_interacting_with_computer and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not is_mask_equipped
	
	# 如果正在戴面具、正在刺杀、或正在用电脑，禁止移动
	if Input.is_action_pressed("ui_accept") or is_trying_to_kill or is_using_computer:
		velocity = Vector2.ZERO
		play_anim("idle")
		move_and_slide()
		return
	# -------------------------
	
	# 如果正在戴面具(按空格) 或者 正在刺杀(满足上面3个条件)，禁止移动
	if Input.is_action_pressed("ui_accept") or is_trying_to_kill:
		velocity = Vector2.ZERO
		play_anim("idle")
		move_and_slide()
		return
	# -------------------------
	
	# --- 3. 移动逻辑 ---
	var input_vector = Input.get_vector("left", "right", "up", "down")
	
	if input_vector != Vector2.ZERO:
		# 初始速度 (走路速度始终保持原样)
		var current_speed = move_speed
		
		# --- 奔跑逻辑 ---
		if Input.is_key_pressed(KEY_SHIFT):
			current_speed *= 2.0 # 先翻倍 (比如 40 -> 80)
			
			# 只在跑步的时候才计算面具惩罚
			if is_mask_equipped:
				current_speed -= 10.0 # 奔跑速度减慢 (80 -> 70)
		# ----------------

		velocity = input_vector * current_speed
		
		# 方向判断
		if input_vector.x != 0:
			last_direction = "r"
			visual.scale.x = -1 if input_vector.x < 0 else 1
		elif input_vector.y < 0:
			last_direction = "u"
			visual.scale.x = 1
		elif input_vector.y > 0:
			last_direction = "d"
			visual.scale.x = 1
			
		play_anim("walk")
	else:
		velocity = Vector2.ZERO
		play_anim("idle")
	
	move_and_slide()

# --- 长按输入处理 ---
func handle_mask_input(delta: float):
	if Input.is_action_pressed("ui_accept"):
		hold_time += delta
		progress_bar.visible = true
		progress_bar.value = hold_time
		
		if hold_time >= hold_threshold:
			toggle_mask_state()
			hold_time = 0.0 
			progress_bar.visible = false
	else:
		hold_time = 0.0
		progress_bar.value = 0
		progress_bar.visible = false

# --- 切换佩戴状态 ---
func toggle_mask_state():
	is_mask_equipped = not is_mask_equipped
	
	if is_mask_equipped:
		current_mask_color = "red" 
		#print("面具已戴上")
	else:
		current_mask_color = "none"
		#print("面具已摘下")
	
	update_mask_visual()

# --- 面具吸附逻辑 ---
func update_mask_visual():
	mask_sprite.visible = is_mask_equipped
	if not is_mask_equipped:
		return

	match last_direction:
		"r": 
			mask_sprite.texture = mask_texture_side
			mask_sprite.position = mask_offset_side
			mask_sprite.z_index = 0 
		"d": 
			mask_sprite.texture = mask_texture_down
			mask_sprite.position = mask_offset_down
		"u": 
			mask_sprite.visible = false

func handle_assassination(delta: float):
	# [修改] 必须有目标，且按住鼠标左键，且【没戴面具】
	if target_enemy and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not is_mask_equipped:
		kill_hold_time += delta
		
		# 1. 每一帧都告诉敌人：保持闪烁！
		if target_enemy.has_method("start_assassination_feedback"):
			target_enemy.start_assassination_feedback()
		
		# 2. 如果时间到了 1 秒
		if kill_hold_time >= kill_threshold:
			# 执行处决
			if target_enemy.has_method("die"):
				target_enemy.die()
			
			# 清理状态
			target_enemy = null
			kill_hold_time = 0.0
			
	else:
		# 松开按键 或 离开了范围 或 【戴上了面具】
		if kill_hold_time > 0:
			# 刚才按了一半被中断了，告诉敌人停止闪烁
			if target_enemy and is_instance_valid(target_enemy):
				target_enemy.stop_assassination_feedback()
			
			# 重置计时
			kill_hold_time = 0.0

# --- [新增] 被敌人调用的函数 (设置目标) ---
func set_assassination_target(enemy_node):
	# 如果已经在刺杀别的敌人，不要轻易切换
	if kill_hold_time > 0 and target_enemy != null:
		return
		
	# 如果旧目标还没死，先让它停止闪烁（防止快速切换目标导致的BUG）
	if target_enemy and is_instance_valid(target_enemy) and target_enemy != enemy_node:
		target_enemy.stop_assassination_feedback()
		
	target_enemy = enemy_node
	# print("当前可刺杀目标: ", target_enemy)

# 原有的动画函数
func play_anim(state: String):
	var prefix = ""
	if current_mask_color != "none":
		prefix = current_mask_color + "_"

	var anim_name = prefix + last_direction + "_" + state
	
	if animator.sprite_frames.has_animation(anim_name):
		animator.play(anim_name)
	else:
		animator.play(last_direction + "_" + state)
