extends CanvasLayer

var score = 0

func show_game_over():
	# 假设你的 Label 路径是 $GameOverLabel
	$GameOverLabel.visible = true

# [标注新增] 胜利显示函数
func show_victory():
	# 1. 弹出胜利文字（你可以复用 GameOverLabel，或者新建一个 VictoryLabel）
	$VictoryLabel.visible = true
	$VictoryLabel.text = "MISSION COMPLETE\n游戏胜利！"
	
	# 2. 停止玩家操作（防止胜利后还能跑）
	var player = get_tree().get_first_node_in_group("player")
	if player:
		player.set_physics_process(false)
	
	# 3. 停顿 3 秒后返回主菜单或重置
	await get_tree().create_timer(3.0).timeout
	# get_tree().change_scene_to_file("res://MainMenu.tscn") # 如果你有主菜单的话
	get_tree().reload_current_scene()

func add_score(amount):
	score += amount
	$ScoreLabel.text = "密匙: " + str(score)
 
