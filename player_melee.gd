extends Node2D

# --- REFERENSI KE SCENE (Main.gd atau Domain.gd) ---
var domain_ref: Node = null

# --- VARIABEL MELEE ---
var sword_combo: int = 0
var galahad_stacks: int = 0
var galahad_parry_active: bool = false
var galahad_parry_cd: float = 0.0
var conductor_charge_timer: float = 0.0
var conductor_charging: bool = false
var conductor_tick_timer: float = 0.0
var stormjade_charge_timer: float = 0.0
var stormjade_charging: bool = false
var hammer_charge_timer: float = 0.0
var hammer_charging: bool = false
var sgs_hit_counter = 0
var sgs_accelerate_stacks = 0
var revenger_target = null
var revenger_stacks = 0
var revenger_timer = 0.0
var revenger_icd: float = 0.0
var chainsaw_use_count = 0
var chainsaw_exhausted_timer = 0.0
const CHAINSAW_MAX_USES = 35  # Setelah 35x pukul → exhausted
const CHAINSAW_EXHAUST_DURATION = 4.0

# --- FUNGSI INIT ---
func setup(domain_node: Node):
	domain_ref = domain_node

# --- HELPER: AMBIL BUFF DAMAGE MULTIPLIER ---
func _get_buff_dmg_mult() -> float:
	if is_instance_valid(domain_ref.main_ref):
		if "buff_dmg_mult" in domain_ref.main_ref:
			return domain_ref.main_ref.buff_dmg_mult
	else:
		if "buff_dmg_mult" in domain_ref:
			return domain_ref.buff_dmg_mult
	return 1.0  # Default kalau tidak ada
# ---------------------------------------------

# --- HELPER: GET ATTACK SPEED WITH SGS BONUS ---
func _get_effective_attack_speed(base_speed: float) -> float:
	if sgs_accelerate_stacks > 0:
		return base_speed / (1.0 + sgs_accelerate_stacks * 0.10)
	return base_speed
# -----------------------------------------------

# --- FUNGSI UTAMA: SERANGAN MELEE ---
func try_melee_attack(target_pos: Vector2, held_item: String, item_stats: Dictionary) -> bool:
	# --- CEK CHAINSAW EXHAUSTED ---
	if held_item == "Maniacal Chainsaw" and chainsaw_exhausted_timer > 0:
		# Masih exhausted, tidak bisa attack
		return false
	# ---------------------------------
	var attack_range = item_stats.get("range", 64.0)
	var base_dmg = int(item_stats.get("damage", 10) * _get_buff_dmg_mult())
	var knockback_power = item_stats.get("knockback", 0.0)
	
	var hit_any = false
	
	for e in domain_ref.enemies:
		if is_instance_valid(e):
			var player_pos = get_parent().global_position
			var enemy_size = e.get_meta("size", 16.0)
			
			# Logic hit detection dengan tolerance khusus Chainsaw (rapid-fire)
			var _hit_tolerance = 32.0
			if held_item == "Maniacal Chainsaw":
				_hit_tolerance = 64.0  # Chainsaw lebih forgiving
			
			if target_pos.distance_to(e.global_position) < (enemy_size + _hit_tolerance) and \
			   player_pos.distance_to(e.global_position) <= (attack_range + enemy_size):
			   
				hit_any = true
				var _melee_dmg = base_dmg
				
				if item_stats.get("weapon_type") == "Magic Damage":
					var _mv = e.get_meta("magic_vuln", 0.0)
					if _mv > 0.0:
						_melee_dmg = int(_melee_dmg * (1.0 + _mv))
				
				if held_item == "Galahad Chimelin":
					_melee_dmg = int(_melee_dmg * (1.0 + galahad_stacks * 0.01))
				
				if held_item == "Iron Sword":
					sword_combo += 1
					if sword_combo >= 3:
						_melee_dmg = int(_melee_dmg * 1.2)
						sword_combo = 0
						domain_ref.show_floating_text("PASSIVE!", e.global_position + Vector2(0, -40), Color.GOLD)
				else:
					sword_combo = 0
				
				if e.get_meta("bleed_dmg", 0) > 0:
					_melee_dmg = int(_melee_dmg * 1.15)
				
				if held_item == "Menacing Dagger" and randf() < 0.3:
					var poison_amount = max(1, int(_melee_dmg * 0.25))
					e.set_meta("poison_dmg", poison_amount)
					e.set_meta("poison_tick", 0.0)
					e.set_meta("poison_rem", 5)
					print("Poison applied! Amount: ", poison_amount)  # Debug
					domain_ref.show_floating_text("POISON!", e.global_position + Vector2(0, -60), Color.GREEN)
				
				if held_item == "Maniacal Chainsaw" and randf() < 0.4:
					e.set_meta("bleed_dmg", max(1, int(_melee_dmg * 0.15)))
					e.set_meta("bleed_tick", 0.0)
					e.set_meta("bleed_rem", 5)
					domain_ref.show_floating_text("BLEED!", e.global_position + Vector2(0, -60), Color.RED)
				
				if held_item == "Sharding Sword":
					var _cv = e.get_meta("magic_vuln", 0.0)
					var _new_vuln = min(_cv + 0.2, 0.6)
					e.set_meta("magic_vuln", _new_vuln)
					e.set_meta("magic_vuln_timer", 5.0)
					domain_ref.show_floating_text("Magic Vuln " + str(int(_new_vuln * 100)) + "%", e.global_position + Vector2(0, -80), Color.PURPLE)
				
				if held_item == "Revenger Crystallinum" and e == revenger_target and revenger_stacks > 0:
					_melee_dmg = int(_melee_dmg * (1.0 + revenger_stacks * 0.30))
				
				var _pre_hp = e.get_meta("hp", 0)
				_apply_damage_to_enemy(e, _melee_dmg)
				
				if held_item == "Silver Gray Sword":
					set_meta("sgs_reset_timer", 5.0)
					sgs_hit_counter += 1
					if sgs_hit_counter >= 5:
						sgs_hit_counter = 0
						if sgs_accelerate_stacks < 5:
							sgs_accelerate_stacks += 1
							domain_ref.show_floating_text("Accelerate " + str(sgs_accelerate_stacks) + "/5", e.global_position + Vector2(0, -80), Color.CYAN)
				
				if held_item == "Galahad Chimelin" and is_instance_valid(e) and e.get_meta("hp", 0) <= 0 and _pre_hp > 0:
					galahad_stacks = min(galahad_stacks + 1, 80)
					domain_ref.show_floating_text("+" + str(galahad_stacks) + "% DMG", get_parent().global_position + Vector2(0, -60), Color.GOLD)
				
				if knockback_power > 0 and is_instance_valid(e):
					var dir = sign(e.global_position.x - get_parent().global_position.x)
					e.global_position.x += dir * knockback_power
					if e.get_meta("type") == "spider":
						e.velocity.x = dir * 600.0
						e.velocity.y = -300.0
						e.set_meta("knockback_timer", 1.0)
				
	# SFX & Visual SELALU muncul
	_play_melee_sfx(held_item)
	
	var slash = ColorRect.new()
	slash.size = Vector2(40, 10)
	slash.color = Color(1, 1, 1, 0.5)
	slash.position = get_parent().global_position + (target_pos - get_parent().global_position).normalized() * 30 - Vector2(20, 5)
	domain_ref.add_child(slash)
	var t = domain_ref.create_tween()
	t.tween_property(slash, "modulate:a", 0.0, 0.2)
	t.tween_callback(slash.queue_free)
	# --- SET COOLDOWN DENGAN SGS BONUS ---
	var _base_speed = item_stats.get("attack_speed", 0.5)
	if _base_speed <= 0: _base_speed = 0.5
	_set_damage_cooldown(_get_effective_attack_speed(_base_speed))
	# ---------------------------------------
	
	# --- CHAINSAW: COUNT USES & CHECK EXHAUSTED ---
	if held_item == "Maniacal Chainsaw":
		chainsaw_use_count += 1
		if chainsaw_use_count >= CHAINSAW_MAX_USES:
			chainsaw_exhausted_timer = CHAINSAW_EXHAUST_DURATION
			domain_ref.show_floating_text("EXHAUSTED!", get_parent().global_position + Vector2(0, -80), Color.RED)
			Sfx.play("machine_exhausted")  # Atau nama SFX exhausted yang ada
	# -----------------------------------------------
	
	return true

# --- FUNGSI: MAINKAN SFX MELEE ---
func _play_melee_sfx(held_item: String):
	match held_item:
		"Wooden Sword", "Menacing Dagger", "Revenger Crystallinum":
			Sfx.play("melee_slash_light")
		"Iron Sword", "Silver Gray Sword", "Stormjade Cutter":
			Sfx.play("melee_slash_standard")
		"Sharding Sword":
			Sfx.play("magic_sword")
		"Galahad Chimelin":
			Sfx.play("heavy_sword")
		"Golden Conductor", "Crystal Hammer":
			Sfx.play("hammer_swing")
		"Maniacal Chainsaw":
			Sfx.play("chainsaw_idle")

# --- FUNGSI: PARRY (GALAHAD) ---
func activate_parry():
	if galahad_parry_cd > 0: return false
	
	galahad_parry_active = true
	galahad_parry_cd = 3.0
	Sfx.play("parry_activate")
	domain_ref.show_floating_text("PARRY!", get_parent().global_position, Color.GOLD)
	
	await get_tree().create_timer(0.5).timeout
	galahad_parry_active = false
	return true

# --- FUNGSI: UPDATE TIMER ---
func update_timers(delta: float):
	if galahad_parry_cd > 0:
		galahad_parry_cd -= delta
	
	if hammer_charging:
		hammer_charge_timer += delta
	
	if stormjade_charging:
		stormjade_charge_timer += delta
	
	if conductor_charging:
		conductor_charge_timer += delta
		conductor_tick_timer += delta
		
		if conductor_tick_timer >= 0.5:
			conductor_tick_timer = 0.0
			_apply_conductor_tick_damage()
	
	if revenger_icd > 0:
		revenger_icd -= delta
		
	if revenger_timer > 0:
		revenger_timer -= delta
		if revenger_timer <= 0:
			revenger_stacks = 0
			revenger_target = null
	
	if sgs_accelerate_stacks > 0:
		var _sgs_t = get_meta("sgs_reset_timer", 5.0) - delta
		if _sgs_t <= 0:
			sgs_accelerate_stacks = 0
			sgs_hit_counter = 0
			remove_meta("sgs_reset_timer")
		else:
			set_meta("sgs_reset_timer", _sgs_t)
			
	# --- CHAINSAW EXHAUSTED TIMER ---
	if chainsaw_exhausted_timer > 0:
		chainsaw_exhausted_timer -= delta
		if chainsaw_exhausted_timer <= 0:
			chainsaw_use_count = 0 

# --- FUNGSI: CONDUCTOR TICK DAMAGE ---
func _apply_conductor_tick_damage():
	var tick_damage = int(54 * 0.05)
	for enemy in domain_ref.enemies.duplicate():
		if not is_instance_valid(enemy): continue
		var dist = get_parent().global_position.distance_to(enemy.global_position)
		if dist < 64.0:
			var enemy_type = enemy.get_meta("type")
			var hp = enemy.get_meta("hp") - tick_damage
			enemy.set_meta("hp", hp)
			
			var bar = enemy.get_meta("hp_bar", null)
			if bar:
				bar.size.x = 30.0 * (float(max(hp, 0)) / enemy.get_meta("max_hp"))
			
			domain_ref.show_floating_text(str(tick_damage), 
				enemy.global_position + Vector2(0, -40), Color.YELLOW)
			
			if hp <= 0:
				var ename = enemy_type.to_lower().replace("_boss", "")
				Sfx.play(ename + "_die")
				if "boss" in enemy_type:
					if is_instance_valid(domain_ref.boss_ui):
						domain_ref.boss_ui.visible = false
					domain_ref.is_boss_defeated = true
					domain_ref.spawn_boss_chest()
				domain_ref.enemies.erase(enemy)
				enemy.queue_free()

# --- FUNGSI: CHARGE RELEASE ---
func handle_charge_release(held_item: String, target_pos: Vector2):
	var _item_db = domain_ref.main_ref.item_data if is_instance_valid(domain_ref.main_ref) else domain_ref.item_data
	
	if held_item == "Crystal Hammer" and hammer_charging:
		hammer_charging = false
		if hammer_charge_timer >= 2.0:
			Sfx.play("heavy_slam")
			_apply_hammer_slam(target_pos)
		else:
			try_melee_attack(target_pos, held_item, _item_db.get(held_item, {}))
		hammer_charge_timer = 0.0
	
	elif held_item == "Stormjade Cutter" and stormjade_charging:
		stormjade_charging = false
		if stormjade_charge_timer >= 3.0:
			Sfx.play("stormjade_dash")
			_apply_stormjade_dash(target_pos)
		else:
			try_melee_attack(target_pos, held_item, _item_db.get(held_item, {}))
		stormjade_charge_timer = 0.0
	
	elif held_item == "Golden Conductor" and conductor_charging:
		conductor_charging = false
		if conductor_charge_timer >= 3.0:
			Sfx.play("heavy_slam")
			_apply_conductor_explosion(target_pos)
		else:
			try_melee_attack(target_pos, held_item, _item_db.get(held_item, {}))
		conductor_charge_timer = 0.0
		conductor_tick_timer = 0.0

# --- FUNGSI: HAMMER SLAM ---
func _apply_hammer_slam(target_pos: Vector2):
	var facing = sign(target_pos.x - get_parent().global_position.x)
	if facing == 0: facing = 1
	var reach = 80.0
	var player_bottom = get_parent().global_position.y + 32
	var stun_damage = int(48 * _get_buff_dmg_mult())
	
	for enemy in domain_ref.enemies.duplicate():
		if not is_instance_valid(enemy): continue
		if enemy.is_queued_for_deletion(): continue
		
		var enemy_size_h = enemy.get_meta("size_h", enemy.get_meta("size", 16.0))
		var enemy_bottom = enemy.global_position.y + enemy_size_h / 2.0
		var tol = max(32.0, enemy_size_h / 2.0 + 8.0)
		
		if abs(enemy_bottom - player_bottom) > tol: continue
		
		var dx = enemy.global_position.x - get_parent().global_position.x
		if facing > 0 and (dx < -16 or dx > reach): continue
		if facing < 0 and (dx > 16 or dx < -reach): continue
		
		_apply_damage_to_enemy(enemy, stun_damage)
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			enemy.set_meta("terrified_timer", 1.5)
			domain_ref.show_floating_text("STUN!", 
				enemy.global_position + Vector2(0, -40), Color.CYAN)
	
	_set_damage_cooldown(1.0)

# --- FUNGSI: STORMJADE DASH ---
func _apply_stormjade_dash(target_pos: Vector2):
	var dir = (target_pos - get_parent().global_position).normalized()
	var max_dist = 128.0
	
	var space = domain_ref.get_world_2d().direct_space_state
	var q = PhysicsRayQueryParameters2D.create(
		get_parent().global_position,
		get_parent().global_position + dir * max_dist,
		1,
		[get_parent()]
	)
	var hit = space.intersect_ray(q)
	
	if hit and not (hit.collider is CharacterBody2D):
		max_dist = max(8.0, get_parent().global_position.distance_to(hit.position) - 16.0)
	
	var end_pos = get_parent().global_position + dir * max_dist
	var dash_rect = Rect2(get_parent().global_position, end_pos - get_parent().global_position)
	dash_rect = dash_rect.abs().grow(50.0)  # Perbesar dari 30.0 ke 50.0
	
	var base_damage = int(25 * 1.5 * _get_buff_dmg_mult())
	var hit_count = 0
	var hit_enemies = []
	
	for enemy in domain_ref.enemies.duplicate():
		if is_instance_valid(enemy) and dash_rect.has_point(enemy.global_position) and enemy not in hit_enemies:
			var this_damage = int(base_damage * (1.0 + hit_count * 0.25))
			_apply_damage_to_enemy(enemy, this_damage)
			hit_enemies.append(enemy)
			hit_count += 1
			if hit_count >= 8: break
	
	get_parent().global_position = end_pos
	_set_damage_cooldown(1.0)

# --- FUNGSI: CONDUCTOR EXPLOSION ---
func _apply_conductor_explosion(target_pos: Vector2):
	var explosion_damage = int(54 * 1.7 * _get_buff_dmg_mult())
	var dir_x = sign(target_pos.x - get_parent().global_position.x)
	if dir_x == 0: dir_x = 1
	
	var player_bottom = get_parent().global_position.y + 32
	var max_dist = 128.0
	
	var ray_y = player_bottom - 12
	var ray_start = Vector2(get_parent().global_position.x, ray_y)
	var ray_end = ray_start + Vector2(dir_x * max_dist, 0)
	
	var space = domain_ref.get_world_2d().direct_space_state
	var q = PhysicsRayQueryParameters2D.create(ray_start, ray_end, 1)
	var hit = space.intersect_ray(q)
	
	if hit:
		max_dist = max(8.0, ray_start.distance_to(hit.position))
	
	for enemy in domain_ref.enemies.duplicate():
		if not is_instance_valid(enemy): continue
		
		var enemy_size_h = enemy.get_meta("size_h", enemy.get_meta("size", 16.0))
		var enemy_bottom = enemy.global_position.y + enemy_size_h / 2.0
		var tol = max(24.0, enemy_size_h / 2.0 + 8.0)
		
		if abs(enemy_bottom - player_bottom) > tol: continue
		
		var dx = enemy.global_position.x - get_parent().global_position.x
		if dir_x > 0 and (dx < -16 or dx > max_dist + 16): continue
		if dir_x < 0 and (dx > 16 or dx < -max_dist - 16): continue
		
		var enemy_type = enemy.get_meta("type")
		var hp = enemy.get_meta("hp") - explosion_damage
		enemy.set_meta("hp", hp)
		
		var ename = enemy_type.to_lower().replace("_boss", "")
		Sfx.play(ename + "_hurt")
		
		if hp <= 0:
			Sfx.play(ename + "_die")
		
		var bar = enemy.get_meta("hp_bar", null)
		if bar:
			bar.size.x = 30.0 * (float(max(hp, 0)) / enemy.get_meta("max_hp"))
		
		domain_ref.show_floating_text(str(explosion_damage), 
			enemy.global_position + Vector2(0, -40), Color.ORANGE)
		
		if hp <= 0:
			_handle_enemy_death(enemy)
	
	var explosion = ColorRect.new()
	explosion.size = Vector2(max_dist, 24)
	if dir_x > 0:
		explosion.position = Vector2(get_parent().global_position.x, player_bottom - 24)
	else:
		explosion.position = Vector2(get_parent().global_position.x - max_dist, player_bottom - 24)
	explosion.color = Color(1.0, 0.8, 0.2, 0.8)
	explosion.z_index = 15
	domain_ref.add_child(explosion)
	
	var t = domain_ref.create_tween()
	t.tween_property(explosion, "modulate:a", 0.0, 0.3)
	t.tween_callback(explosion.queue_free)
	
	_set_damage_cooldown(1.0)

# --- FUNGSI: RESET ---
func reset():
	sword_combo = 0
	galahad_stacks = 0
	galahad_parry_active = false
	galahad_parry_cd = 0.0
	conductor_charging = false
	conductor_charge_timer = 0.0
	conductor_tick_timer = 0.0
	hammer_charging = false
	hammer_charge_timer = 0.0
	stormjade_charging = false
	stormjade_charge_timer = 0.0
	sgs_hit_counter = 0
	sgs_accelerate_stacks = 0
	revenger_target = null
	revenger_stacks = 0
	revenger_timer = 0.0
	revenger_icd = 0.0

# --- FUNGSI: MULAI CHARGE MELEE ---
func start_melee_charge(held_item: String):
	if held_item == "Crystal Hammer":
		hammer_charging = true
		hammer_charge_timer = 0.0
		Sfx.play("hammer_charge")
	elif held_item == "Stormjade Cutter":
		stormjade_charging = true
		stormjade_charge_timer = 0.0
		Sfx.play("stormjade_charge")
	elif held_item == "Golden Conductor":
		conductor_charging = true
		conductor_charge_timer = 0.0
		conductor_tick_timer = 0.0
		Sfx.play("conductor_charge")
	elif held_item == "Galahad Chimelin":
		activate_parry()

# --- FUNGSI: TRACK REVENGER ATTACKER ---
func track_revenger_attacker(attacker):
	var _idx = 0
	if is_instance_valid(domain_ref.main_ref):
		if "selected_hotbar_index" in domain_ref.main_ref:
			_idx = domain_ref.main_ref.selected_hotbar_index
		elif "selected_home_slot" in domain_ref.main_ref:
			_idx = domain_ref.main_ref.selected_home_slot
	else:
		if "selected_hotbar_index" in domain_ref:
			_idx = domain_ref.selected_hotbar_index
		elif "selected_home_slot" in domain_ref:
			_idx = domain_ref.selected_home_slot
	var held_item = Global.hotbar_items[_idx]
	
	if held_item != "Revenger Crystallinum":
		return
	
	if not is_instance_valid(attacker): 
		return
	
	if revenger_icd > 0:
		return
		
	if revenger_target == attacker:
		revenger_stacks = min(revenger_stacks + 1, 3)
	else:
		revenger_target = attacker
		revenger_stacks = 1
	
	revenger_timer = 5.0
	revenger_icd = 0.5
	
	domain_ref.show_floating_text("Revenge +" + str(revenger_stacks * 30) + "%", 
		get_parent().global_position + Vector2(0, -100), Color.RED)

# --- FUNGSI: HANDLE PARRY COUNTER (GALAHAD) ---
func handle_parry_counter(target_pos: Vector2) -> bool:
	if not galahad_parry_active:
		return false
	
	galahad_parry_active = false
	_set_damage_cooldown(0.7)
	Sfx.play("parry_slash")
	domain_ref.show_floating_text("PARRIED!", get_parent().global_position + Vector2(0, -40), Color.GOLD)
	
	var _idx = 0
	if is_instance_valid(domain_ref.main_ref):
		if "selected_hotbar_index" in domain_ref.main_ref:
			_idx = domain_ref.main_ref.selected_hotbar_index
		elif "selected_home_slot" in domain_ref.main_ref:
			_idx = domain_ref.main_ref.selected_home_slot
	else:
		if "selected_hotbar_index" in domain_ref:
			_idx = domain_ref.selected_hotbar_index
		elif "selected_home_slot" in domain_ref:
			_idx = domain_ref.selected_home_slot
	var _weapon = Global.hotbar_items[_idx]
	
	if _weapon == "Galahad Chimelin":
		var _uid = Global.hotbar_uuids[_idx]
		var _item_db = domain_ref.main_ref.item_data if is_instance_valid(domain_ref.main_ref) else domain_ref.item_data
		var _stats = Global.get_effective_stats(_weapon, _item_db.get(_weapon, {}), _uid)
		
		var _counter_dmg = int(_stats.get("damage", 65) * 1.75 * _get_buff_dmg_mult())
		var _facing = sign(target_pos.x - get_parent().global_position.x)
		if _facing == 0: _facing = 1
		
		for _e in domain_ref.enemies.duplicate():
			if not is_instance_valid(_e): continue
			var _e_half_w = _e.get_meta("size", 16.0) / 2.0
			var _dist = get_parent().global_position.distance_to(_e.global_position) - _e_half_w
			if _dist > 128: continue
			
			var _dx = _e.global_position.x - get_parent().global_position.x
			var _edge_left = _dx - _e_half_w
			var _edge_right = _dx + _e_half_w
			if _facing > 0 and _edge_right < -16: continue
			if _facing < 0 and _edge_left > 16: continue
			
			var _ct = _e.get_meta("type")
			var _ce = _e.get_meta("exp") if _e.has_meta("exp") else 0
			var _dmg_left = _counter_dmg
			
			if _ct == "cave_slime" and _e.get_meta("armor_hp", 0) > 0:
				var _armor = _e.get_meta("armor_hp")
				var _absorbed = min(_dmg_left, _armor)
				_e.set_meta("armor_hp", _armor - _absorbed)
				_e.set_meta("armor_regen_timer", 0.0)
				_dmg_left -= _absorbed
				domain_ref.show_floating_text(str(_absorbed) + " (Armor)", _e.global_position + Vector2(0, -60), Color.YELLOW)
			
			if _dmg_left > 0:
				var _hp = _e.get_meta("hp") - _dmg_left
				_e.set_meta("hp", _hp)
				
				if domain_ref.has_method("update_enemy_hp_bar"):
					domain_ref.update_enemy_hp_bar(_e)
				else:
					var _bar = _e.get_meta("hp_bar", null)
					if _bar: _bar.size.x = 30.0 * (float(max(_hp, 0)) / _e.get_meta("max_hp"))
					
				domain_ref.show_floating_text(str(_dmg_left) + " PARRY!", _e.global_position + Vector2(0, -40), Color.GOLD)
			else:
				if domain_ref.has_method("update_enemy_hp_bar"):
					domain_ref.update_enemy_hp_bar(_e)
			
			var _kb_dir = sign(_e.global_position.x - get_parent().global_position.x)
			if _kb_dir == 0: _kb_dir = _facing
			
			# Aman untuk Home.gd (tidak punya _safe_knockback)
			if domain_ref.has_method("_safe_knockback"):
				domain_ref._safe_knockback(_e, _kb_dir, 64)
			elif _e.get_meta("type") == "dummy":
				# Visual knockback khusus dummy di home
				var _base_x = _e.position.x
				var _t = domain_ref.create_tween()
				_t.tween_property(_e, "position:x", _base_x + _kb_dir * 64, 0.1)
				_t.tween_property(_e, "position:x", _base_x, 0.1)
			
			if _e.has_meta("knockback_timer"):
				_e.set_meta("knockback_timer", 1.0)
			
			if _e.get_meta("hp", 1) <= 0:
				galahad_stacks = min(galahad_stacks + 1, 80)
				domain_ref.show_floating_text("+" + str(galahad_stacks) + "% DMG", get_parent().global_position + Vector2(0, -60), Color.GOLD)
				
				if _ct == "boss_spider":
					if domain_ref.has_method("spawn_final_lift"): domain_ref.spawn_final_lift()
					if domain_ref.has_method("give_boss_loot"): domain_ref.give_boss_loot()
					if is_instance_valid(domain_ref.boss_hp_ui): domain_ref.boss_hp_ui.visible = false
				elif "boss" in _ct:
					if domain_ref.has_method("spawn_boss_chest"): domain_ref.spawn_boss_chest()
					if is_instance_valid(domain_ref.boss_ui): domain_ref.boss_ui.visible = false
				
				if domain_ref.has_method("gain_exp"): domain_ref.gain_exp(_ce)
				if domain_ref.has_method("drop_loot"): domain_ref.drop_loot(_ct)
				
				domain_ref.enemies.erase(_e)
				if is_instance_valid(_e):
					_e.queue_free()
		
		var _fan = ColorRect.new()
		_fan.size = Vector2(128, 80)
		if _facing > 0:
			_fan.position = Vector2(get_parent().global_position.x, get_parent().global_position.y - 40)
		else:
			_fan.position = Vector2(get_parent().global_position.x - 128, get_parent().global_position.y - 40)
		_fan.color = Color(1.0, 0.9, 0.3, 0.7)
		_fan.z_index = 15
		domain_ref.add_child(_fan)
		var _t = domain_ref.create_tween()
		_t.tween_property(_fan, "modulate:a", 0.0, 0.3)
		_t.tween_callback(_fan.queue_free)
	
	return true

# --- FUNGSI JEMBATAN: DAMAGE MUSUH (UNIVERSAL) ---
func _apply_damage_to_enemy(enemy, amount):
	# Jika di Domain.gd (punya fungsi damage_enemy), pakai itu
	if domain_ref.has_method("damage_enemy"):
		domain_ref.damage_enemy(enemy, amount, true)
	else:
		# Jika di Main.gd (tidak ada fungsi damage_enemy), hitung manual
		var hp = enemy.get_meta("hp") - amount
		enemy.set_meta("hp", hp)
		
		if domain_ref.has_method("update_enemy_hp_bar"):
			domain_ref.update_enemy_hp_bar(enemy)
			
		domain_ref.show_floating_text(str(amount), enemy.global_position + Vector2(0, -40), Color.RED)
		
		if hp <= 0:
			_handle_enemy_death(enemy)

# --- FUNGSI: UNIVERSAL DEATH HANDLER ---
func _handle_enemy_death(enemy):
	var _ct = enemy.get_meta("type", "")
	var _ce = enemy.get_meta("exp", 0)
	
	# 1. EXP & LOOT (Untuk Main.gd)
	if domain_ref.has_method("gain_exp"): domain_ref.gain_exp(_ce)
	if domain_ref.has_method("drop_loot"): domain_ref.drop_loot(_ct)
	if domain_ref.has_method("_try_drop_hammer_ore"): domain_ref._try_drop_hammer_ore(enemy)
	
	# 2. BOSS SPIDER (Khusus Main.gd)
	if _ct == "boss_spider":
		if domain_ref.has_method("spawn_final_lift"): domain_ref.spawn_final_lift()
		if domain_ref.has_method("give_boss_loot"): domain_ref.give_boss_loot()
		if is_instance_valid(domain_ref.boss_hp_ui): domain_ref.boss_hp_ui.visible = false
	# 3. BOSSES LAIN (Khusus Domain.gd)
	elif "boss" in _ct:
		if domain_ref.has_method("spawn_boss_chest"): domain_ref.spawn_boss_chest()
		if is_instance_valid(domain_ref.boss_ui): domain_ref.boss_ui.visible = false
		
	# 4. HAPUS MUSUH DARI SCENE
	domain_ref.enemies.erase(enemy)
	if is_instance_valid(enemy):
		enemy.queue_free()

# --- HELPER: SET DAMAGE COOLDOWN (BULLETPROOF) ---
func _set_damage_cooldown(value: float):
	print("DEBUG: Mencoba set cooldown ke ", value) # <-- TAMBAHKAN INI UNTUK CEK
	
	# 1. Cek langsung di domain_ref (biasanya domain.gd atau main.gd)
	if "damage_cooldown" in domain_ref:
		domain_ref.damage_cooldown = value
		return
	elif "attack_cooldown" in domain_ref:
		domain_ref.attack_cooldown = value
		return
	elif "home_attack_cooldown" in domain_ref:
		domain_ref.home_attack_cooldown = value
		return
		
	# 2. Cek di main_ref (jika ada)
	if is_instance_valid(domain_ref.main_ref):
		if "damage_cooldown" in domain_ref.main_ref:
			domain_ref.main_ref.damage_cooldown = value
			return
		elif "attack_cooldown" in domain_ref.main_ref:
			domain_ref.main_ref.attack_cooldown = value
			return
		elif "home_attack_cooldown" in domain_ref.main_ref:
			domain_ref.main_ref.home_attack_cooldown = value
			return
			
	print("DEBUG: GAGAL set cooldown! Variabel tidak ditemukan.") # <-- TAMBAHKAN INI
# -----------------------------------
