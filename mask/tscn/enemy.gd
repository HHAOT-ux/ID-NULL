extends CharacterBody2D

# --- 1. 配置参数 ---
enum State { STATIONARY, PATROL }

@export_category("Enemy Settings")
@export var behavior_type: State = State.STATIONARY 
@export var move_speed: float = 40.0
@export var color_prefix: String = "red_"  # 例如 "red_", "blue_"
@export var visual_enemy: Node2D 
@export var animator: AnimatedSprite2D

@export_category("Patrol Setup")
@export var patrol_points: Array[Node2D] 
@export var wait_time: float = 1.5

# --- 2. 内部变量 ---
var current_point_index: int = 0
var is_waiting: bool = false

# 初始朝向设置
@export_enum("r", "l", "u", "d") var initial_direction: String = "r"
@onready var last_direction: String = initial_direction

# 视野变量
var target_in_sight: Node2D = null 
@onready var nav_agent: NavigationAgent2D = $NavigationAgent2D
@onready var idle_timer: Timer = $IdleTimer

# 组件获取
@onready var vision_pivot: Node2D = $VisionPivot
@onready var raycast: RayCast2D = $VisionPivot/RayCast2D

# [新增] 刺杀闪烁相关的变量
var flash_tween: Tween

# [新增] 僵直状态开关
var is_stunned: bool = false

func _ready() -> void:
	# [关键修复 1] 告诉射线：我是你爸爸，别撞我！
	# 防止射线从体内发出时直接撞到敌人自己的碰撞体
	raycast.add_exception(self)
	raycast.enabled = true
	
	nav_agent.path_desired_distance = 10.0
	nav_agent.target_desired_distance = 10.0
	
	idle_timer.timeout.connect(_on_timer_timeout)
	
	if behavior_type == State.PATROL and patrol_points.size() > 0:
		nav_agent.target_position = patrol_points[current_point_index].global_position

	# [初始化] 根据编辑器设置的 initial_direction 旋转视线
	match initial_direction:
		"r": 
			vision_pivot.rotation_degrees = 0
			visual_enemy.scale.x = 1
		"d": 
			vision_pivot.rotation_degrees = 90
			visual_enemy.scale.x = 1
		"l": 
			vision_pivot.rotation_degrees = 180
			visual_enemy.scale.x = -1
		"u": 
			vision_pivot.rotation_degrees = -90
			visual_enemy.scale.x = 1
	
	play_anim("idle")

func _physics_process(_delta: float) -> void:
	# --- 视线检测 ---
	# 只要玩家还在扇形区域内，就一直发射射线检查有没有墙挡着
	if target_in_sight != null:
		check_line_of_sight()

	# --- [新增] 僵直逻辑 (优先级最高) ---
	# 如果处于僵直状态 (正在被刺杀/受伤)，完全停止行动
	if is_stunned:
		velocity = Vector2.ZERO # 速度归零
		play_anim("idle")       # 播放待机动画 (或者你可以做一个 hurt 受伤动画)
		move_and_slide()        # 应用停止
		return                  # 直接跳过后面的巡逻逻辑！
	# --------------------------------

	# --- 移动逻辑 ---
	if is_waiting:
		play_anim("idle")
		return

	var move_dir = Vector2.ZERO
	
	if behavior_type == State.PATROL:
		if nav_agent.is_navigation_finished():
			start_wait()
			return
		var next_pos = nav_agent.get_next_path_position()
		move_dir = global_position.direction_to(next_pos)
	
	if move_dir != Vector2.ZERO:
		velocity = move_dir * move_speed
		
		# --- 方向判断与 Visual 翻转 ---
		if abs(move_dir.x) > 0.1:
			last_direction = "r"
			visual_enemy.scale.x = -1 if move_dir.x < 0 else 1
		elif move_dir.y < 0:
			last_direction = "u"
			visual_enemy.scale.x = 1
		elif move_dir.y > 0:
			last_direction = "d"
			visual_enemy.scale.x = 1
		
		# [同步旋转] 让视线跟着移动方向转
		update_vision_direction(move_dir)
		play_anim("walk")
	else:
		velocity = Vector2.ZERO
		play_anim("idle")

	move_and_slide()

# --- 动画播放 (带容错) ---
func play_anim(state: String):
	# 优先找带颜色的动画 (如 red_d_walk)，找不到就播通用的 (d_walk)
	var anim_name = color_prefix + last_direction + "_" + state
	if animator.sprite_frames.has_animation(anim_name):
		animator.play(anim_name)
	else:
		animator.play(last_direction + "_" + state)

# --- 视线平滑旋转 ---
func update_vision_direction(dir: Vector2):
	var target_angle = dir.angle()
	# 0.2 是旋转速度，越小越慢
	vision_pivot.rotation = lerp_angle(vision_pivot.rotation, target_angle, 0.2)

# --- 巡逻等待逻辑 ---
func start_wait():
	is_waiting = true
	idle_timer.start(wait_time)

func _on_timer_timeout():
	is_waiting = false
	if patrol_points.size() > 0:
		current_point_index = (current_point_index + 1) % patrol_points.size()
		nav_agent.target_position = patrol_points[current_point_index].global_position

# --- [信号连接] 扇形区域进出 ---
# 请确保 VisionCone 的 body_entered 信号连到了这里
func _on_vision_cone_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		target_in_sight = body

# 请确保 VisionCone 的 body_exited 信号连到了这里
func _on_vision_cone_body_exited(body: Node2D) -> void:
	if body == target_in_sight:
		target_in_sight = null

# --- [核心] 射线检测逻辑 ---
func check_line_of_sight():
	# [关键修复 2] 坐标系转换修正
	# 必须使用 raycast.to_local()，因为射线本身跟着 VisionPivot 旋转了。
	# 如果只用 to_local()，它是相对于敌人身体的，会导致朝下看时射线射歪。
	raycast.target_position = raycast.to_local(target_in_sight.global_position)
	raycast.force_raycast_update()
	
	# 2. 如果发生了碰撞（意味着视线被挡住了）
	if raycast.is_colliding():
		#var collider = raycast.get_collider()
		
		# --- [新增] 只有向上看的时候，打印到底撞到了谁 ---
		#if last_direction == "u":
			#print("【调试】向上看时，射线撞到了：", collider.name)
			
			# 这里的输出会告诉你真相：
			# 如果是 "VisionCone" -> 哪怕是 Area2D，你也没关 RayCast 的 Areas 检测。
			# 如果是 "TileMap" -> 墙太厚了，或者射线发射点在墙里。
			# 如果是 "Enemy" -> 撞到自己了（虽然加了 exception，但也可能撞到了子节点）。
			# 如果是 "Player" -> 哎？如果撞到 Player，说明你的 Mask 没取消勾选 Player 层！
		pass
	# 3. [判定逻辑] 
	# 如果没撞到任何东西（is_colliding 为 false），说明没撞墙，那就是看见了
	else:
		check_mask_compliance(target_in_sight)

# --- 面具颜色检查 ---
func check_mask_compliance(player: Node2D):
	# 把 "red_" 变成 "red"
	var my_zone = color_prefix.trim_suffix("_")
	
	# 读取玩家身上的变量
	if "current_mask_color" in player:
		if player.current_mask_color != my_zone:
			# --- [标注修改：开始] ---
			# 1. 停止玩家移动（防止死掉后还能跑）
			if player.has_method("set_physics_process"):
				player.set_physics_process(false)
			
			# 2. 显示 Game Over 文字 (调用下面创建的 UI)
			var ui = get_tree().current_scene.find_child("UI", true, false)
			if ui and ui.has_method("show_game_over"):
				ui.show_game_over()
			
			# 3. 停顿 3 秒
			await get_tree().create_timer(3.0).timeout
			
			# 4. 之后再重启场景
			get_tree().reload_current_scene()
			# --- [标注修改：结束] ---
			# print("安全：面具颜色正确")
			pass


func _on_back_stab_zone_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		# 告诉玩家：我是你的可刺杀目标
		if body.has_method("set_assassination_target"):
			body.set_assassination_target(self)


func _on_back_stab_zone_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		# 告诉玩家：你离我不够近了，取消目标
		if body.has_method("set_assassination_target"):
			body.set_assassination_target(null)
			

# --- [新增] 视觉反馈：开始被刺杀（闪烁） ---
func start_assassination_feedback():
	# [新增] 开启僵直：被抓住了，别动！
	is_stunned = true
	# 如果已经在闪了，就别重置
	if flash_tween and flash_tween.is_running():
		return
	
	# 创建一个 Tween 动画
	flash_tween = create_tween()
	# 循环模式
	flash_tween.set_loops() 
	
	# 效果：0.25秒变红/透明，0.25秒变回原样 -> 1秒内刚好闪两次
	# 变红 (modulate)
	flash_tween.tween_property(visual_enemy, "modulate", Color(10, 0, 0, 1), 0.25) # 强红色
	# 变回
	flash_tween.tween_property(visual_enemy, "modulate", Color.WHITE, 0.25)

# --- [新增] 视觉反馈：刺杀中断（恢复） ---
func stop_assassination_feedback():
	# [新增] 解除僵直：玩家松手了，继续巡逻
	is_stunned = false
	
	if flash_tween:
		flash_tween.kill() # 杀掉动画
	visual_enemy.modulate = Color.WHITE # 强制恢复原色

# --- [新增] 死亡逻辑 ---
func die():
	print("敌人被暗杀！")
	# 可以在这里播放死亡音效或特效
	# ...
	queue_free() # 消失
