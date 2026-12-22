extends RefCounted
# Interface language. The game text is written in Russian; English is a lookup on the way to
# the screen, so the rules, events and tests keep working with one set of strings.
# Russian for phones set to Russian or Ukrainian, English for every other language.

static var lang := ""
static var cache := {}

static func detect() -> String:
	if lang == "":
		var code := OS.get_locale_language().to_lower()
		# For checking: "-- lang=en" on the command line, or ?lang=en in the browser address.
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("lang="): code = arg.substr(5)
		if OS.has_feature("web"):
			var asked = str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('lang')||''"))
			if asked != "": code = asked.to_lower()
		lang = "ru" if code in ["ru", "uk"] else "en"
	return lang

static func english() -> bool:
	return detect() == "en"

# Whole strings: short labels that must not be matched inside longer text.
const EXACT := {
	"Л": "L", "П": "R", "А": "U", "БЛОК": "BLOCK",
	"ВЫ": "YOU", "СОП.": "OPP.",
	"Лёгкий": "Easy", "Средний": "Medium", "Тяжёлый": "Hard",
	"Прямой": "Jab", "Хук": "Hook", "Защита": "Guard", "Апперкот": "Uppercut",
	"II": "II", "VS": "VS",
	# Photo poses and the card button: whole labels only (ХУК is inside other words).
	"ПОЗА": "POSE", "СТОЙКА": "STANCE", "ДЖЕБ": "JAB", "ХУК": "HOOK", "АПЕРКОТ": "UPPERCUT", "ПОБЕДА": "VICTORY", "ПОКЛОН": "BOW", "НЕ-НЕ": "NO-NO", "КАРТОЧКА": "CARD",
}

# Phrases, replaced inside longer text (names in a status line, numbers in a timer).
# Longer phrases are tried first, so a phrase wins over the words it contains.
const PHRASES := {
	"КУКУРУЗИНА": "CORN", "Собери все звёзды": "Earn all stars", "ПОВЕРНУТЬ": "ROTATE", "СУПЕРТЯЖ": "SUPER HEAVY", "ЗОЛОТОЙ ПОЧАТОК": "GOLDEN COB", "Золотой початок": "Golden Cob",
	"ЗАКРЫТ": "LOCKED", "Открывается в карьере": "Unlock in Career", "победой над": "by beating",
	"Звёзды": "Stars", "КАРЬЕРА": "CAREER", " из 6 соперников": " of 6 rivals", "БЫСТРЫЙ БОЙ": "QUICK FIGHT",
	"Любой боец, любой бот": "Pick a fighter and a bot", "С другом по коду": "Play with a room code",
	"Победа": "Victory", "Нокаутом": "By knockout", "Без нокдауна": "Stay on your feet",
	" монет": " coins", "всего ": "total ", "ТВОЙ БОЕЦ": "YOUR FIGHTER", "ПРОЙДЕН": "CLEARED",
	"В БОЙ": "FIGHT", "Победи ": "Beat ", "МАГАЗИН": "SHOP", "ПРОКАЧКА": "TRAINING",
	"ТЫ ЧЕМПИОН ГРИЛЬ-БОКСА!": "GRILL BOXING CHAMPION!", "СНЯТЬ": "REMOVE", "НАДЕТЬ": "EQUIP",
	"ПРИМЕРИТЬ": "TRY ON", "КУПИТЬ": "BUY",
	"Примеряй бесплатно. Купленное носишь в карьере, быстрых и онлайн-боях.": "Try on for free. Wear purchases in Career, Quick Fight and online.",
	"БОЕЦ": "FIGHTER", "МАКС": "MAX", "ЛИСТАЙ ДАЛЬШЕ": "KEEP SWIPING", "УДАРЫ": "HITS", "РАУНДЫ": "ROUNDS",
	"Деление качается по трети. Супер-удар (зажать П) открывается с силой 90.": "Three steps per bar. Unlock the super punch (hold R) at 90 power.",
	"ОТКРЫТ НОВЫЙ БОЕЦ: ": "NEW FIGHTER: ", "Новые звёзды": "New stars", "К ЛЕСТНИЦЕ": "LADDER", "СЛЕДУЮЩИЙ": "NEXT",
	"ТЮФЯК": "PUSHOVER", "Прячется за перчатками. Ищи, где открыт.": "Hides behind his gloves. Look for an opening.",
	"ШУСТРИК": "SPEEDY", "Бегает по рингу и колет издали. Зажми в угол.": "Circles and jabs from range. Corner him.",
	"БУЛЬДОГ": "BULLDOG", "Прёт вперёд без остановки. Встречай на входе.": "Always on the attack. Catch him coming in.",
	"ТЯЖЕЛОВЕС": "HEAVYWEIGHT", "Медленный, но супер-хук сносит с ног.": "Slow, but his super hook floors you.",
	"ХИТРЕЦ": "TRICKSTER", "Ждёт твоего промаха и сразу наказывает.": "Punishes every miss with a counter.",
	"ЧЕМПИОН": "CHAMPION", "Читает твои любимые удары. Меняй тактику.": "Reads your favorite punches. Mix it up.",
	"ВАЙФАРЕРЫ": "WAYFARERS", "АВИАТОРЫ": "AVIATORS", "КРУГЛЫЕ": "ROUND",
	"ОЧКИ": "SHADES", "Тёмные очки. Соперник не видит, куда ты смотришь.": "Hide your eyes from your opponent.",
	"ЩЕТИНА": "STUBBLE", "Трёхдневная небритость. Суровый вид.": "Three days without a shave.",
	"ШАПКА-ПЕТУШОК": "SKI HAT", "Вязаная шапка «СПОРТ» с кисточкой. Шаурме не налезает.": "Knitted sports hat with a tassel. Does not fit Shawarma.",
	"БОКСЁРСКИЕ БИНТЫ": "HAND WRAPS", "Вместо перчаток. Краснеют от точных ударов.": "Replace gloves. Turn red as punches land.",
	"СТОП!": "STOP!", "Рефери осматривает бойца": "The ref checks the fighter", "КАРУСЕЛЬ!": "WHIRLWIND!",
	"Рефери останавливает бой": "The ref stops the fight", "Бой продолжается": "The fight goes on",
	# Fighters
	"ГОРЧИЦА": "MUSTARD", "КЕТЧУП": "KETCHUP", "СОСИСКА": "SAUSAGE", "ОГУРЕЦ": "PICKLE",
	"КАБАЧОК": "SQUASH", "ШАУРМА": "SHAWARMA",
	"ГОРЯЧАЯ ТРОЙКА": "HOT THREE", "ХРУСТ": "CRUNCH", "ТЯЖЁЛЫЙ ПРЕСС": "HEAVY PRESS", "ВЕРТЕЛ": "SPIT ROAST",
	"Горячая тройка": "Hot Three", "Хруст": "Crunch", "Тяжёлый пресс": "Heavy Press", "Вертел": "Spit Roast",
	"УНИВЕРСАЛ": "ALL-ROUNDER", "СКОРОСТНОЙ": "SPEEDSTER", "ТАНК": "TANK", "НОКАУТЁР": "KNOCKOUT ARTIST",
	# Fight calls
	"ГОТОВ!": "READY!", "ЗАМАХ СБИТ!": "WIND-UP BROKEN!", "ТОЛЧОК": "SHOVE",
	"ЗАЩИТА ПРОБИТА": "GUARD BROKEN", "ТОЧНЫЙ БЛОК": "PERFECT BLOCK", "СУПЕРУДАР!": "SUPER PUNCH!",
	"ХУК СБОКУ": "SIDE HOOK", "ЛЕВЫЙ ПРЯМОЙ": "LEFT JAB", "ПРАВЫЙ ХУК": "RIGHT HOOK",
	"АППЕРКОТ В КОРПУС": "BODY UPPERCUT", "ПРЯМОЙ В КОРПУС": "BODY JAB", "ХУК В КОРПУС": "BODY HOOK",
	"АППЕРКОТ": "UPPERCUT", "КОМБО ×": "COMBO ×", "ЗА КАНАТЫ!": "THROUGH THE ROPES!", "ФОЛ!": "FOUL!",
	"Второй удар ниже пояса  ·  дисквалификация: ": "Second low blow  ·  disqualified: ",
	"Удар ниже пояса  ·  предупреждение: ": "Low blow  ·  warning: ",
	"БОЙ!": "FIGHT!", "НОКДАУН!": "KNOCKDOWN!", "НОКАУТ!": "KNOCKOUT!", "ВСТАЁТ!": "HE'S UP!",
	"ПЕРЕРЫВ": "BREAK", "Ничья": "Draw", " берёт раунд": " takes the round", "  ·  +24 здоровья": "  ·  +24 health",
	"ДЖЕБ · ХУК · АППЕРКОТ": "JAB · HOOK · UPPERCUT", "ТРОЙКА": "THREE", "ДВА ХУКА + АППЕРКОТ": "TWO HOOKS + UPPERCUT",
	"ДВОЙКА": "ONE-TWO", "ХУК · АППЕРКОТ": "HOOK · UPPERCUT", "ДЖЕБ · АППЕРКОТ": "JAB · UPPERCUT",
	"ДВОЙНОЙ ДЖЕБ": "DOUBLE JAB",
	# Fighter cards
	"ВЫБЕРИ СВОЕГО БОЙЦА": "PICK YOUR FIGHTER", "ВЫБЕРИ СОПЕРНИКА": "PICK YOUR OPPONENT", "ВЫБЕРИ БОЙЦА": "PICK YOUR FIGHTER",
	"ШАГ ": "STEP ", "До старта: ": "Starts in: ", " сек": " s",
	"СКОРОСТЬ": "SPEED", "СИЛА": "POWER", "ВЫНОСЛИВОСТЬ": "STAMINA", "ДОСЯГАЕМОСТЬ": "REACH",
	"СУПЕР-ХУК": "SUPER HOOK", "Зажми  П  на 1 секунду и отпусти": "Hold  R  for 1 second, then let go",
	" урона": " damage", "ГОТОВО": "READY", "ДАЛЕЕ": "NEXT", "НАЗАД": "BACK", "ВЫБРАТЬ": "SELECT",
	"листай свайпом": "swipe to browse",
	# Fight screen
	"Поверните телефон": "Turn your phone", "РАУНД  ": "ROUND  ",
	"Жми быстрее, пока не досчитали до 10!": "Tap fast before the count reaches 10!",
	"Стрелки/WASD    Q  Прямой    E  Хук    Z  Апперкот    R  Блок    ↓+удар  в корпус    ↓↓+удар  в пах    R+→→  толчок    ←←  отскок":
		"Arrows/WASD    Q  Jab    E  Hook    Z  Uppercut    R  Block    ↓+punch  body    ↓↓+punch  low blow    R+→→  shove    ←←  step back",
	# Pause and results
	"ПАУЗА": "PAUSED", "Осталось ": "Left: ", "ПРОДОЛЖИТЬ": "RESUME", "В меню": "Menu", "В МЕНЮ": "MENU",
	"НИЧЬЯ": "DRAW", "ПОБЕДА": "VICTORY", "ПОРАЖЕНИЕ": "DEFEAT", "НОКАУТ": "KNOCKOUT",
	"ДИСКВАЛИФИКАЦИЯ": "DISQUALIFICATION", "РЕШЕНИЕ СУДЕЙ": "JUDGES' DECISION",
	"Удары  ": "Punches  ", "     Раунды  ": "     Rounds  ", "РЕВАНШ": "REMATCH",
	"Ждём решения о реванше": "Waiting for a rematch", "СЛОЖНОСТЬ БОТА": "BOT DIFFICULTY", "НАЧАТЬ БОЙ": "START FIGHT",
	"ЗВУК ВКЛ": "SOUND ON", "ЗВУК ВЫКЛ": "SOUND OFF", "КОММЕНТ. ВКЛ": "COMMENTS ON", "КОММЕНТ. ВЫКЛ": "COMMENTS OFF",
	"РЕФЕРИ ВКЛ": "REFEREE ON", "РЕФЕРИ ВЫКЛ": "REFEREE OFF", "ЭКОНОМИЯ": "BATTERY SAVER", "ГРАФИКА HDR": "HDR GRAPHICS",
	"ПОЛНЫЙ ЭКРАН": "FULL SCREEN",
	# Menus
	"ВЫБЕРИТЕ РЕЖИМ ИГРЫ": "CHOOSE A GAME MODE", "ОДИНОЧНАЯ ИГРА": "SINGLE PLAYER", "ИГРА ПО СЕТИ": "ONLINE",
	"Один игрок против бота": "You against the bot", "Комната с другом по коду": "Play a friend with a room code",
	"ОНЛАЙН-БОЙ": "ONLINE FIGHT", "ОТМЕНА": "CANCEL", "Введите один общий код комнаты": "Enter one shared room code",
	"СОЗДАТЬ КОМНАТУ": "CREATE ROOM", "ПОДКЛЮЧИТЬСЯ": "JOIN", "БОЕЦ ВЫБРАН": "FIGHTER PICKED",
	"Оба бойца готовы": "Both fighters are ready", "Ждём, пока соперник выберет бойца…": "Waiting for the opponent to pick…",
	"ЖДЁМ СОПЕРНИКА": "WAITING FOR OPPONENT", "Хост начнёт бой, когда оба будут готовы": "The host starts the fight when both are ready",
	"Код комнаты (3–16 символов)": "Room code (3–16 characters)",
	"Введите общий код комнаты и создайте её или подключитесь": "Enter a shared room code, then create or join the room",
	# Online status
	"Ошибка синхронизации боя": "Fight sync error", "Соперник не отвечает": "Opponent is not responding",
	"Готовим бойцов и ринг": "Preparing fighters and ring", "Готовим ринг": "Preparing the ring",
	"Не удалось дождаться соперника. Создайте комнату заново.": "The opponent didn't make it. Create the room again.",
	"Загружаем звук": "Loading sound", "Ждём соперника": "Waiting for opponent", "Синхронизация": "Syncing",
	"Ошибка подготовки боя": "Fight setup error", "Выбор бойцов не совпал. Пересоздайте комнату.": "Fighter picks didn't match. Create the room again.",
	"К бою!": "Fight!", "Потеряна синхронизация боя": "Fight sync lost",
	" FPS · кадр до ": " FPS · frame up to ", " · сеть до ": " · network up to ", " · буфер ": " · buffer ", " · пауз ": " · stalls ", " мс": " ms",
	"Имя: 3–16 латинских букв, цифр, _ или -": "Code: 3–16 Latin letters, digits, _ or -",
	"Не удалось начать подключение ": "Couldn't start connecting ", "Подключаемся к комнате ": "Connecting to room ",
	"Время комнаты истекло": "The room timed out", "Связь потеряна": "Connection lost",
	"Комната не найдена или имя уже занято. Проверьте имя и интернет.": "Room not found or the code is taken. Check the code and your internet.",
	"Комната ": "Room ", ": создана. Ждём второго игрока…": ": created. Waiting for the second player…",
	": подключились. Ждём второго игрока…": ": joined. Waiting for the second player…",
	"Игрок подключён. Проверяем связь…": "Player connected. Checking the connection…",
	"Оба игрока подключены. Проверяю ping…": "Both players connected. Checking ping…",
	"Связь проверена · ping ": "Connection OK · ping ", "Время на выбор бойца и старт вышло": "Time to pick and start ran out",
	"Соперник отключился": "The opponent left", "Сервер отклонил действие: ": "The server refused: ", "ошибка": "error",
	"НАПОМНИТЬ ЧЕРЕЗ 3 ДНЯ БЕЗ ИГРЫ": "REMIND ME AFTER 3 DAYS AWAY", "НАПОМИНАНИЕ ВКЛ · ОТКЛЮЧИТЬ": "REMINDER ON · TURN OFF",
	"УВЕДОМЛЕНИЯ · ОТКРЫТЬ НАСТРОЙКИ": "NOTIFICATIONS · OPEN SETTINGS", "ОБНОВЛЕНИЯ": "UPDATES",
	"ГОТОВИМ РИНГ": "PREPARING THE RING", "ЗАГРУЗКА": "LOADING", "ОШИБКА ЗАГРУЗКИ": "LOADING FAILED",
	"Разные версии игры. Обновите игру на обоих устройствах.": "Different game versions. Update the game on both devices.",
	"КАРТОЧКА БОЙЦА": "FIGHTER CARD", "СФОТОГРАФИРОВАТЬ": "TAKE A PHOTO",
	"НА НЁМ": "WEARING", "Ничего из магазина": "Nothing from the shop",
	"Очки «": "Glasses «", "Щетина": "Stubble", "Шапка-петушок": "Bobble hat", "Кепка-сеточка": "Trucker cap", "Бинты": "Hand wraps",
	"НА ГОЛОВУ": "HEADWEAR", "КЕПКА-СЕТОЧКА": "TRUCKER CAP", "Тракер из 90-х: орёл, USA, сетка на затылке.": "A 90s trucker: eagle, USA, mesh at the back.",

	"Крути бойца пальцем": "Drag to turn him", "СОХРАНИТЬ В ГАЛЕРЕЮ": "SAVE TO GALLERY", "ЕЩЁ СНИМОК": "ANOTHER SHOT",
	"ГРИЛЬ-БОКС": "GRILL BOXING", "Снимок скачан: выложи его в ": "Photo downloaded: post it to ", "Снимок скачан": "Photo downloaded",
	"Выбери ": "Pick ", " в списке": " in the list", " не найден: выбери, куда отправить": " not found: pick where to send it",
	"Сохранено в галерею": "Saved to the gallery", "Разреши доступ к фото и нажми ещё раз": "Allow photo access and tap again",
	"Не получилось сохранить": "Could not save", "Не получилось поделиться": "Could not share",
	"Обнови игру, чтобы сохранять снимки": "Update the game to save photos", "Обнови игру, чтобы делиться снимками": "Update the game to share photos",
	"Сохранено в «Изображения/Grill Boxing»": "Saved to «Pictures/Grill Boxing»", ": выложи его в ": ": post it to ", " с телефона": " from your phone",
}

static var ordered := []

# Text as the player should see it.
static func t(text: String) -> String:
	if not english() or text == "": return text
	if cache.has(text): return cache[text]
	var out := text
	if EXACT.has(text):
		out = EXACT[text]
	else:
		if ordered.is_empty():
			ordered = PHRASES.keys()
			ordered.sort_custom(func(x, y): return x.length() > y.length())
		for phrase in ordered:
			if out.find(phrase) >= 0: out = out.replace(phrase, PHRASES[phrase])
		# Fighter names are shown in capitals but stored in title case.
		for name in ["Сосиска", "Огурец", "Кабачок", "Шаурма", "Кукурузина"]:
			if out.find(name) >= 0: out = out.replace(name, PHRASES[name.to_upper()].capitalize())
	# Timers and stats make new strings every second: keep the cache small.
	if cache.size() > 1500: cache.clear()
	cache[text] = out
	return out
