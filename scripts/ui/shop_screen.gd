class_name ShopScreen
extends GameScreen
## Counter of the parts shop: buy new and used goods, sell what is carried.

const TABS := ["Tools", "Parts", "Fluids", "Supplies", "Road trip"]

var tab := 1
var _inventory: Inventory
var _wallet: Wallet
var _tabs: HBoxContainer
var _goods: VBoxContainer
var _own: VBoxContainer


func setup(inventory: Inventory, wallet: Wallet) -> void:
	_inventory = inventory
	_wallet = wallet


func _ready() -> void:
	super()
	tab_count = TABS.size()
	close_action = "inventory"
	_title.text = "Auto Parts"
	var left := VBoxContainer.new()
	_body.add_child(left)
	_tabs = HBoxContainer.new()
	left.add_child(_tabs)
	_goods = _list(left, 600, 442)
	var right := VBoxContainer.new()
	_body.add_child(right)
	_text(right, "Sell what you carry", 19)
	_own = _list(right, 430, 450)
	_inventory.changed.connect(_refresh)
	_wallet.changed.connect(_refresh)


func show_shop() -> void:
	open()
	_refresh()


func select_tab(index: int) -> void:
	tab = index
	_refresh()


func _refresh() -> void:
	if not visible:
		return
	_subtitle.text = "You have %s" % Wallet.money(_wallet.balance)
	if _wallet.debt > 0:
		_subtitle.text += "   On your tab: %s" % Wallet.money(_wallet.debt)
	_clear(_tabs)
	for i in TABS.size():
		_button(_tabs, TABS[i], select_tab.bind(i), tab == i)
	_clear(_goods)
	match tab:
		0:
			for id: StringName in PriceList.TOOLS:
				_offer(InventoryItem.Kind.TOOL, id)
		1:
			for id: StringName in PriceList.PARTS:
				_offer(InventoryItem.Kind.PART, id)
		2:
			for id: StringName in PriceList.FLUIDS:
				_offer(InventoryItem.Kind.FLUID, id)
		3:
			for id: StringName in PriceList.CONSUMABLES:
				_offer(InventoryItem.Kind.CONSUMABLE, id)
		4:
			for id: StringName in PriceList.SUPPLIES:
				if id not in [&"pistol", ItemCatalog.AMMO]:  # those are only found on the road
					_offer(InventoryItem.Kind.SUPPLY, id)
	_clear(_own)
	for item in _inventory.items:
		if not PriceList.can_sell(item):
			continue
		var row := HBoxContainer.new()
		_own.add_child(row)
		_text(row, item.label(), 15).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_button(row, "Sell  %s" % Wallet.money(PriceList.sell(item)), sell.bind(item))
	if _own.get_child_count() == 0:
		_text(_own, "Nothing to sell. Your basic tools are not for sale.", 15, Color(0.7, 0.75, 0.8))


func _offer(kind: InventoryItem.Kind, id: StringName) -> void:
	var row := HBoxContainer.new()
	_goods.add_child(row)
	var text := InventoryItem.name_of(kind, id)
	if kind == InventoryItem.Kind.FLUID:
		text += " (%.0f L)" % ItemCatalog.FLUIDS[id][1]
	_text(row, text).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if kind == InventoryItem.Kind.PART:
		_buy_button(row, "Used %.0f%%  " % PriceList.USED_HEALTH, PriceList.used_part(id), buy_used.bind(id))
	if kind == InventoryItem.Kind.TOOL and _inventory.has_tool(id):
		_button(row, "You have it", Callable(self, "_refresh")).disabled = true
	else:
		_buy_button(row, "New  " if kind == InventoryItem.Kind.PART else "Buy  ", PriceList.buy(kind, id), buy.bind(kind, id))


func _buy_button(row: Control, text: String, cents: int, action: Callable) -> void:
	var button := _button(row, text + Wallet.money(cents), action)
	button.custom_minimum_size.x = 130
	button.disabled = not _wallet.can_pay(cents)


func buy(kind: InventoryItem.Kind, id: StringName) -> bool:
	if kind == InventoryItem.Kind.TOOL and _inventory.has_tool(id):
		return false
	if not _wallet.pay(PriceList.buy(kind, id), "Bought: %s" % InventoryItem.name_of(kind, id)):
		return false
	_inventory.add(InventoryItem.create(kind, id))
	return true


func buy_used(id: StringName) -> bool:
	if not _wallet.pay(PriceList.used_part(id), "Bought used: %s" % InventoryItem.name_of(InventoryItem.Kind.PART, id)):
		return false
	var item := InventoryItem.create(InventoryItem.Kind.PART, id)
	item.wear = 100.0 - PriceList.USED_HEALTH
	_inventory.add(item)
	return true


func sell(item: InventoryItem) -> bool:
	if item not in _inventory.items or not PriceList.can_sell(item):
		return false
	var price := PriceList.sell(item)
	_inventory.remove(item)
	_wallet.earn(price, "Sold: %s" % InventoryItem.name_of(item.kind, item.id))
	return true
