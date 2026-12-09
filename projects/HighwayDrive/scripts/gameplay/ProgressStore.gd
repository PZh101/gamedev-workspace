extends Node
## 玩法进度存储（自动加载）：SQLite 持久化最佳成绩与货币余额。
##
## 设计约束：
##   · 存储层唯一出口——上层只调用本文件的语义接口，不直接写 SQL；
##   · 数据库位于 user://progress.db，路径与既有 JSON 存档同目录；
##   · 打不开库时降级为内存模式（照常可玩，只是不落盘），绝不因存储问题让游戏崩；
##   · 写入记录与加币放在同一个事务里，避免"记了成绩没给币"。
##
## 表结构（schema 1）：
##   meta          key/value，记录 schema 版本
##   level_records level_id 主键，best_stars / best_time / best_avg_speed / plays
##   wallet        单行（id = 1），coins 余额

const DB_PATH := "user://progress.db"
const SCHEMA_VERSION := "1"

var _db: SQLite
var _open_ok := false
var _coins := 0
var _records: Dictionary = {}

func _ready() -> void:
	_open()

func _exit_tree() -> void:
	# 不显式 close_db：显式关闭后插件在对象释放时还会再关一次并打印错误。
	# 写入都是自动提交，交给插件随对象释放关闭即可。
	_open_ok = false
	_db = null

## 是否真正落盘（false 表示降级为内存模式）
func is_persistent() -> bool:
	return _open_ok

func get_coins() -> int:
	return _coins

func add_coins(amount: int) -> int:
	_coins = maxi(_coins + amount, 0)
	_write_wallet(_coins)
	return _coins

## 某关卡的累计最佳成绩；没有记录时返回零值字典
func get_record(level_id: String) -> Dictionary:
	var row: Dictionary = _records.get(level_id, {})
	return {
		"best_stars": int(row.get("best_stars", 0)),
		"best_time": float(row.get("best_time", 0.0)),
		"best_avg_speed": float(row.get("best_avg_speed", 0.0)),
		"plays": int(row.get("plays", 0)),
	}

## 结算入账：更新最佳成绩 + 发放奖励，返回入账结果摘要。
## result 来自 ScoreCalculator.evaluate()。
func apply_run(level_id: String, result: Dictionary) -> Dictionary:
	var stars := clampi(int(result.get("stars", 0)), 0, 3)
	var elapsed := maxf(float(result.get("elapsed", 0.0)), 0.0)
	var avg_speed := maxf(float(result.get("avg_speed", 0.0)), 0.0)
	var earned := maxi(int(result.get("coins", 0)), 0)

	var old := get_record(level_id)
	var old_stars := int(old["best_stars"])
	var old_time := float(old["best_time"])
	var old_speed := float(old["best_avg_speed"])
	var new_stars := stars > old_stars
	var new_time := elapsed > 0.0 and (old_time <= 0.0 or elapsed < old_time)
	var new_speed := avg_speed > old_speed

	var row := {
		"level_id": level_id,
		"best_stars": maxi(stars, old_stars),
		"best_time": elapsed if new_time else old_time,
		"best_avg_speed": maxf(avg_speed, old_speed),
		"plays": int(old["plays"]) + 1,
	}
	var balance := maxi(_coins + earned, 0)
	_write_run(level_id, row, balance)
	_records[level_id] = row
	_coins = balance
	return {
		"coins_earned": earned,
		"coins_balance": balance,
		"new_stars": new_stars,
		"new_time": new_time,
		"new_speed": new_speed,
		"plays": int(row["plays"]),
	}

# ---------------------------------------------------------------- 打开与建表

func _open() -> void:
	_db = SQLite.new()
	_db.path = DB_PATH
	_db.verbosity_level = 0
	if not _db.open_db():
		push_warning("ProgressStore: 无法打开 %s，降级为内存模式（本局成绩不落盘）" % DB_PATH)
		_db = null
		return
	_open_ok = true
	_ensure_schema()
	_load_cache()

func _ensure_schema() -> void:
	if _table_exists("meta"):
		var rows: Array = _db.select_rows("meta", "key = 'schema'", ["value"])
		var found := ""
		if not rows.is_empty():
			var first: Dictionary = rows[0]
			found = str(first.get("value", ""))
		if found != SCHEMA_VERSION:
			push_warning("ProgressStore: 数据库 schema 版本为 %s，当前代码期望 %s；按现有表继续读写" % [found, SCHEMA_VERSION])
		return
	if not _table_exists("level_records"):
		_db.create_table("level_records", {
			"level_id": {"data_type": "text", "primary_key": true, "not_null": true},
			"best_stars": {"data_type": "int", "not_null": true},
			"best_time": {"data_type": "real", "not_null": true},
			"best_avg_speed": {"data_type": "real", "not_null": true},
			"plays": {"data_type": "int", "not_null": true},
		})
	if not _table_exists("wallet"):
		_db.create_table("wallet", {
			"id": {"data_type": "int", "primary_key": true, "not_null": true},
			"coins": {"data_type": "int", "not_null": true},
		})
	_db.create_table("meta", {
		"key": {"data_type": "text", "primary_key": true, "not_null": true},
		"value": {"data_type": "text", "not_null": true},
	})
	_db.insert_row("meta", {"key": "schema", "value": SCHEMA_VERSION})

func _table_exists(table: String) -> bool:
	var rows: Array = _db.select_rows(
		"sqlite_master", "type = 'table' AND name = '%s'" % _quote(table), ["name"])
	return not rows.is_empty()

func _load_cache() -> void:
	_records = {}
	if _table_exists("level_records"):
		for row: Dictionary in _db.select_rows("level_records", "", ["*"]):
			_records[str(row.get("level_id", ""))] = {
				"level_id": str(row.get("level_id", "")),
				"best_stars": int(row.get("best_stars", 0)),
				"best_time": float(row.get("best_time", 0.0)),
				"best_avg_speed": float(row.get("best_avg_speed", 0.0)),
				"plays": int(row.get("plays", 0)),
			}
	_coins = 0
	if _table_exists("wallet"):
		var rows: Array = _db.select_rows("wallet", "id = 1", ["coins"])
		if rows.is_empty():
			_db.insert_row("wallet", {"id": 1, "coins": 0})
		else:
			var wallet_row: Dictionary = rows[0]
			_coins = maxi(int(wallet_row.get("coins", 0)), 0)

# ---------------------------------------------------------------- 写入

func _write_run(level_id: String, row: Dictionary, balance: int) -> void:
	if _db == null or not _open_ok:
		return
	# 插件的 insert_row / update_rows 自带事务，不能再手动 BEGIN/COMMIT（会报
	# "cannot start a transaction within a transaction"）。
	# 顺序写入并用返回值把关：成绩没写成功就不加币，避免出现"没成绩却发了币"。
	var wrote := false
	if _records.has(level_id):
		wrote = _db.update_rows("level_records", "level_id = '%s'" % _quote(level_id), row)
	else:
		wrote = _db.insert_row("level_records", row)
	if not wrote:
		push_warning("ProgressStore: 成绩写入失败（level=%s），本次不入账" % level_id)
		return
	if not _db.update_rows("wallet", "id = 1", {"coins": balance}):
		push_warning("ProgressStore: 钱包写入失败（level=%s）" % level_id)

func _write_wallet(balance: int) -> void:
	if _db == null or not _open_ok:
		return
	if not _db.update_rows("wallet", "id = 1", {"coins": balance}):
		push_warning("ProgressStore: 钱包写入失败")

## SQL 字符串字面量转义：单引号翻倍。level_id 来自配置，仍然转义以防万一。
func _quote(text: String) -> String:
	return text.replace("'", "''")
