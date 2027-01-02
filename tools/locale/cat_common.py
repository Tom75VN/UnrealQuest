# -*- coding: utf-8 -*-
# Shared / UI-surface strings. key -> (en, fr, ru, cn)

STRINGS = {}

STRINGS.update({
# --- common ------------------------------------------------------------------
"COMMON_YES": ("yes", "oui", "да", "是"),
"COMMON_NO": ("no", "non", "нет", "否"),
"COMMON_ON": ("on", "activé", "вкл", "开"),
"COMMON_OFF": ("off", "désactivé", "выкл", "关"),
"COMMON_CLOSE": ("Close", "Fermer", "Закрыть", "关闭"),
"COMMON_UNKNOWN": ("Unknown", "Inconnu", "Неизвестно", "未知"),
"COMMON_NONE": ("none", "aucun", "нет", "无"),
"COMMON_NONE_ANGLED": ("<none>", "<aucun>", "<нет>", "<无>"),
"COMMON_NOTHING": ("nothing", "rien", "ничего", "无"),
"COMMON_NOT_FOUND": ("not found", "introuvable", "не найдено", "未找到"),

# --- support popup (Core/SupportPopup.lua) -----------------------------------
"SUPPORT_POPUP_TITLE": (
    "|cffffffffUnreal |cfff5ae0aQuest|r",
    "|cffffffffUnreal |cfff5ae0aQuest|r",
    "|cffffffffUnreal |cfff5ae0aQuest|r",
    "|cffffffffUnreal |cfff5ae0aQuest|r",
),
"SUPPORT_POPUP_QUESTION": (
    "Do you like it?",
    "Vous l'aimez ?",
    "Вам нравится?",
    "喜欢吗？",
),
"SUPPORT_POPUP_MESSAGE": (
    "Press the heart on its page to add your like.",
    "Appuyez sur le coeur de sa page pour mettre votre like.",
    "Нажмите на сердечко на его странице, чтобы поставить лайк.",
    "请在插件页面点击爱心来点赞。",
),
"SUPPORT_POPUP_THANKS": (
    "THANKS FOR YOUR SUPPORT!",
    "MERCI POUR VOTRE SOUTIEN !",
    "СПАСИБО ЗА ПОДДЕРЖКУ!",
    "感谢您的支持！",
),
"SUPPORT_POPUP_ALREADY_LIKED": (
    "I already liked it",
    "J'ai deja mis un like",
    "Я уже поставил лайк",
    "我已经点赞了",
),
"SUPPORT_POPUP_WILL_LIKE": (
    "OK, I will add a like",
    "OK, je mets un like",
    "ОК, поставлю лайк",
    "好的，我会去点赞",
),

# --- quest status shared by tracker, map and minimap -------------------------
"QUEST_STATUS_READY_TO_TURN_IN": (
    "Ready to turn in",
    "Prête à rendre",
    "Готово к сдаче",
    "可以交任务",
),
"QUEST_VENDOR_SELLS": (
    "Sells for your quests:",
    "Vend pour vos quêtes :",
    "Продаёт для ваших заданий:",
    "为你的任务出售：",
),
"QUEST_STATUS_IN_PROGRESS": (
    "In progress",
    "En cours",
    "В процессе",
    "进行中",
),

# --- tooltip label/value pairs -----------------------------------------------
"TOOLTIP_LEVEL": ("Level:", "Niveau :", "Уровень:", "等级："),
"TOOLTIP_ZONE": ("Zone:", "Zone :", "Зона:", "区域："),
"TOOLTIP_TYPE": ("Type:", "Type :", "Тип:", "类型："),
"TOOLTIP_TYPE_UNIT": ("Unit", "Créature", "Существо", "生物"),
"TOOLTIP_TYPE_OBJECT": ("Object", "Objet", "Объект", "物件"),
"TOOLTIP_STATUS": ("Status:", "État :", "Статус:", "状态："),
"TOOLTIP_TRACKED": ("Tracked:", "Suivie :", "Отслеживается:", "已追踪："),
"TOOLTIP_TURNS_IN": ("Turns in:", "Rend :", "Принимает:", "可交任务："),
"TOOLTIP_REQUIRED": ("Required:", "Requis :", "Требуется:", "需求："),

# --- tracker window ----------------------------------------------------------
# The map tracker header's "Show all areas" switch. Shorter than
# SETTINGS_MAP_SHOW_ALL_AREAS: it shares the 220px title line with the title,
# the count and the collapse button.
"TRACKER_MAP_ALL_AREAS": ("All areas", "Toutes zones", "Все области", "全部区域"),
# The map tracker's page row, between its two arrows: current page, page count.
"TRACKER_MAP_PAGE": ("Page %s/%s", "Page %s/%s", "Страница %s/%s", "第 %s/%s 页"),
"TRACKER_HINT_LEFT_CLICK": (
    "Left-Click: follow quest",
    "Clic gauche : suivre la quête",
    "ЛКМ: следовать за заданием",
    "左键：跟随任务",
),
"TRACKER_HINT_ALT_CLICK": (
    "Alt-Click: open in Quest Log",
    "Alt+clic : ouvrir dans le journal de quêtes",
    "Alt+ЛКМ: открыть в журнале заданий",
    "Alt+左键：在任务日志中打开",
),
"TRACKER_HINT_SHIFT_CLICK": (
    "Shift-Click: remove from tracker",
    "Maj+clic : retirer du suivi",
    "Shift+ЛКМ: убрать из трекера",
    "Shift+左键：从追踪器中移除",
),
"TRACKER_HINT_CTRL_CLICK": (
    "Ctrl-Click: show on the map",
    "Ctrl+clic : afficher sur la carte",
    "Ctrl+ЛКМ: показать на карте",
    "Ctrl+左键：在地图上显示",
),
"TRACKER_HINT_MAP_CLICK": (
    "Left-Click with the map open: also open its zone",
    "Clic gauche carte ouverte : ouvrir aussi sa zone",
    "ЛКМ при открытой карте: также открыть её зону",
    "地图打开时左键：同时打开其区域",
),
"TRACKER_HINT_RIGHT_CLICK": (
    "Right-Click: fold objectives",
    "Clic droit : replier les objectifs",
    "ПКМ: свернуть цели",
    "右键：折叠目标",
),
"TRACKER_ITEM_HINT": (
    "Click: use this item",
    "Clic : utiliser cet objet",
    "ЛКМ: использовать предмет",
    "点击：使用此物品",
),
"TRACKER_ITEM_COOLDOWN_SECONDS": (
    "Cooldown: %d s",
    "Recharge : %d s",
    "Восстановление: %d с",
    "冷却：%d 秒",
),
"TRACKER_ITEM_COOLDOWN_MINUTES": (
    "Cooldown: %d min",
    "Recharge : %d min",
    "Восстановление: %d мин",
    "冷却：%d 分钟",
),
"TRACKER_ZONE_EMPTY": (
    "No quests in this zone",
    "Aucune quête dans cette zone",
    "В этой зоне нет заданий",
    "这个区域没有可做的任务",
),
"TRACKER_WARN_NO_POSITION": (
    "the tracker window could not report its position; it will reopen where it was",
    "la fenêtre de suivi n'a pas pu indiquer sa position ; elle rouvrira au même endroit",
    "окно трекера не смогло сообщить свою позицию; оно откроется там же, где было",
    "追踪器窗口无法报告其位置；它将在原处重新打开",
),
"TRACKER_WARN_NO_WINDOW": (
    "the quest tracker window could not be created; the tracker is unavailable",
    "la fenêtre de suivi de quêtes n'a pas pu être créée ; le suivi est indisponible",
    "окно трекера заданий не удалось создать; трекер недоступен",
    "无法创建任务追踪器窗口；追踪器不可用",
),
"MOBILE_TRACKER_WARN_NO_FRAME": (
    "the mobile quest tracker could not be created; the full tracker window is used",
    "le suivi de quêtes mobile n'a pas pu être créé ; la fenêtre de suivi complète est utilisée",
    "мобильный трекер заданий не удалось создать; используется полное окно трекера",
    "无法创建移动端任务追踪器；改用完整追踪器窗口",
),
"MOBILE_TRACKER_TURN_IN": (
    "Ready to turn in",
    "Prête à être rendue",
    "Можно сдать",
    "可以交付",
),
# The mobile tracker's anchor in unrealUI's edit mode.
"MOVER_LABEL_MOBILE_TRACKER": (
    "Quest Tracker",
    "Suivi de quetes",
    "Трекер заданий",
    "任务追踪器",
),
# The bar shown while the mobile tracker is being moved (after a hold on it).
"MOBILE_TRACKER_MOVE_HINT": (
    "Drag to move the tracker, tap to finish",
    "Glissez pour deplacer le suivi, touchez pour terminer",
    "Перетащите трекер, нажмите для завершения",
    "拖动以移动追踪器，点击完成",
),
"MOBILE_TRACKER_JOURNAL": (
    "Open Journal",
    "Ouvrir le journal",
    "Открыть журнал",
    "打开日志",
),
# The open mobile tracker when there is no quest to show.
"MOBILE_TRACKER_NO_QUEST": (
    "No quest tracked",
    "Aucune quete suivie",
    "Нет отслеживаемых заданий",
    "没有追踪的任务",
),
# After the closed mobile tracker's objective: how many other objectives of
# the quest are still open. A count, the same in every language.
"MOBILE_TRACKER_MORE": (
    "+%d",
    "+%d",
    "+%d",
    "+%d",
),
# --- mobile quest journal (Quest/MobileJournal.lua) -------------------------
"MOBILE_JOURNAL_WARN_NO_FRAME": (
    "the mobile quest journal could not be created; the standard quest log is used",
    "le journal de quêtes mobile n'a pas pu être créé ; le journal standard est utilisé",
    "мобильный журнал заданий не удалось создать; используется обычный журнал",
    "无法创建移动端任务日志；改用标准任务日志",
),
"MOBILE_JOURNAL_TITLE": (
    "Quest Log",
    "Journal de quêtes",
    "Журнал заданий",
    "任务日志",
),
"MOBILE_JOURNAL_COUNT": (
    "%d / %d Quests",
    "%d / %d quêtes",
    "Заданий: %d / %d",
    "%d / %d 个任务",
),
"MOBILE_JOURNAL_COUNT_ONLY": (
    "%d Quests",
    "%d quêtes",
    "Заданий: %d",
    "%d 个任务",
),
"MOBILE_JOURNAL_TAB_ALL": (
    "All",
    "Toutes",
    "Все",
    "全部",
),
"MOBILE_JOURNAL_TAB_ZONE": (
    "Zone",
    "Zone",
    "Зона",
    "区域",
),
"MOBILE_JOURNAL_SEARCH_HINT": (
    "Search quests",
    "Rechercher une quête",
    "Поиск заданий",
    "搜索任务",
),
"MOBILE_JOURNAL_OTHER": (
    "Other",
    "Autres",
    "Прочее",
    "其他",
),
"MOBILE_JOURNAL_FAILED": (
    "Failed",
    "Échouée",
    "Провалено",
    "已失败",
),
"MOBILE_JOURNAL_READY": (
    "Ready to turn in",
    "Prête à être rendue",
    "Можно сдать",
    "可以交付",
),
"MOBILE_JOURNAL_LEVEL": (
    "Level %s",
    "Niveau %s",
    "Уровень %s",
    "等级 %s",
),
"MOBILE_JOURNAL_DESCRIPTION": (
    "Description",
    "Description",
    "Описание",
    "描述",
),
"MOBILE_JOURNAL_REWARDS": (
    "Rewards",
    "Récompenses",
    "Награды",
    "奖励",
),
"MOBILE_JOURNAL_CHOOSE": (
    "Choose one of:",
    "Choisissez parmi :",
    "Выберите одну награду:",
    "选择一项：",
),
"MOBILE_JOURNAL_RECEIVE": (
    "You will receive:",
    "Vous recevrez :",
    "Вы получите:",
    "你将获得：",
),
"MOBILE_JOURNAL_SHOW_MAP": (
    "Show on Map",
    "Voir sur la carte",
    "На карте",
    "在地图上显示",
),
"MOBILE_JOURNAL_FOLLOW": (
    "Follow Quest",
    "Suivre la quête",
    "Вести к заданию",
    "导航至任务",
),
"MOBILE_JOURNAL_UNFOLLOW": (
    "Stop Following",
    "Ne plus suivre",
    "Прекратить навигацию",
    "停止导航",
),
"MOBILE_JOURNAL_LINK_CHAT": (
    "Link the Quest",
    "Lier la quête",
    "Ссылка на задание",
    "链接任务",
),
"QUEST_LINK_SHARED_NAME": (
    "Several quests share this name",
    "Plusieurs quêtes portent ce nom",
    "Это название носят несколько заданий",
    "有多个同名任务",
),
"QUEST_LINK_ON_LOG": (
    "In your quest log",
    "Dans votre journal de quêtes",
    "В вашем журнале заданий",
    "在你的任务日志中",
),
"QUEST_LINK_COMPLETE": ("Complete", "Terminée", "Выполнено", "已完成"),
"MOBILE_JOURNAL_SHARE": (
    "Share Quest",
    "Partager la quête",
    "Поделиться заданием",
    "共享任务",
),
"MOBILE_JOURNAL_ABANDON": (
    "Abandon Quest",
    "Abandonner la quête",
    "Отказаться от задания",
    "放弃任务",
),
"MOBILE_JOURNAL_ABANDON_CONFIRM": (
    "Tap again to abandon",
    "Touchez encore pour abandonner",
    "Нажмите ещё раз",
    "再点一次以放弃",
),
"MOBILE_JOURNAL_EMPTY": (
    "No quests here.",
    "Aucune quête ici.",
    "Здесь нет заданий.",
    "这里没有任务。",
),
"MOBILE_JOURNAL_EMPTY_LOG": (
    "Your quest log is empty.",
    "Votre journal de quêtes est vide.",
    "Ваш журнал заданий пуст.",
    "你的任务日志是空的。",
),
"MOBILE_JOURNAL_NO_SELECTION": (
    "Select a quest.",
    "Choisissez une quête.",
    "Выберите задание.",
    "请选择一个任务。",
),
"MAP_DRAWER_QUESTS": (
    "Quests (%d)",
    "Quetes (%d)",
    "Задания (%d)",
    "任务 (%d)",
),
"MAP_DRAWER_FILTERS": (
    "Filters",
    "Filtres",
    "Фильтры",
    "筛选",
),
"MAP_DRAWER_JOURNAL": (
    "Quest Journal",
    "Journal de quetes",
    "Журнал заданий",
    "任务日志",
),
"MAP_NOTICE_UNREALMAP_TITLE": (
    "unrealMap recommended",
    "unrealMap recommande",
    "Рекомендуется unrealMap",
    "推荐安装 unrealMap",
),
"MAP_NOTICE_UNREALMAP_TEXT": (
    "Install the unrealMap addon for a full-screen HD map made for mobile.",
    "Installez l'addon unrealMap pour une carte HD en plein ecran, pensee pour mobile.",
    "Установите аддон unrealMap: полноэкранная HD-карта для мобильных устройств.",
    "安装 unrealMap 插件，获得为移动端设计的全屏高清地图。",
),
"MAP_DRAWER_EMPTY_ZONE": (
    "No quests in this zone.",
    "Aucune quete dans cette zone.",
    "В этой зоне нет заданий.",
    "该区域没有任务。",
),
"MAP_DRAWER_EMPTY": (
    "Your quest log is empty.",
    "Votre journal de quetes est vide.",
    "Ваш журнал заданий пуст.",
    "你的任务日志是空的。",
),
"MAP_DRAWER_WARN_NO_FRAME": (
    "the quest drawer could not be created on the mobile world map",
    "le tiroir de quetes n'a pas pu etre cree sur la carte du monde mobile",
    "панель заданий на мобильной карте мира не удалось создать",
    "无法在移动端世界地图上创建任务抽屉",
),
"MAP_CARD_FOLLOW": (
    "Follow",
    "Suivre",
    "Следовать",
    "跟随",
),
"MAP_LAYER_CATEGORY": ("Unreal Quest", "Unreal Quest", "Unreal Quest", "Unreal Quest"),
"MAP_LAYER_QUEST_MARKERS": (
    "Quest markers",
    "Marqueurs de quete",
    "Метки заданий",
    "任务标记",
),
"RARE_WARN_DRAG_FAILED": (
    "the alert card refused to move (StartMoving failed)",
    "la carte d'alerte a refusé de bouger (échec de StartMoving)",
    "карточка оповещения отказалась перемещаться (StartMoving не сработал)",
    "提醒卡片拒绝移动（StartMoving 失败）",
),
"TRACKER_WARN_DRAG_FAILED": (
    "the tracker window refused to move (StartMoving failed)",
    "la fenêtre de suivi a refusé de bouger (échec de StartMoving)",
    "окно трекера отказалось перемещаться (StartMoving не сработал)",
    "追踪器窗口拒绝移动（StartMoving 失败）",
),
"NAV_WARN_DRAG_FAILED": (
    "the navigator refused to move (StartMoving failed)",
    "le navigateur a refuse de bouger (echec de StartMoving)",
    "навигатор отказался перемещаться (StartMoving не сработал)",
    "导航器拒绝移动（StartMoving 失败）",
),
"NAV_WARN_NO_HANDLE": (
    "the navigator drag handle could not be created",
    "la zone de deplacement du navigateur n'a pas pu etre creee",
    "не удалось создать область перетаскивания навигатора",
    "无法创建导航器拖动区域",
),
"NAV_WARN_NO_POSITION": (
    "the navigator's new position could not be saved",
    "la nouvelle position du navigateur n'a pas pu etre enregistree",
    "не удалось сохранить новое положение навигатора",
    "无法保存导航器的新位置",
),
"MOVER_LABEL_NAVIGATOR": (
    "Navigation Arrow",
    "Fleche de navigation",
    "Стрелка навигации",
    "导航箭头",
),
"MOVER_LABEL_MOB_NAVIGATOR": (
    "Creature Arrow",
    "Fleche de creature",
    "Стрелка к существу",
    "生物箭头",
),
"MOBNAV_WARN_DRAG_FAILED": (
    "the mob navigator refused to move (StartMoving failed)",
    "le navigateur de creature a refuse de bouger (echec de StartMoving)",
    "навигатор существ отказался перемещаться (StartMoving не сработал)",
    "生物导航拒绝移动（StartMoving 失败）",
),
"MOBNAV_WARN_NO_HANDLE": (
    "the mob navigator drag handle could not be created",
    "la zone de deplacement du navigateur de creature n'a pas pu etre creee",
    "не удалось создать область перетаскивания навигатора существ",
    "无法创建生物导航的拖动区域",
),
"MOBNAV_WARN_NO_POSITION": (
    "the mob navigator's new position could not be saved",
    "la nouvelle position du navigateur de creature n'a pas pu etre enregistree",
    "не удалось сохранить новое положение навигатора существ",
    "无法保存生物导航的新位置",
),
"NAV_DISTANCE": (
    "%s yd",
    "%s m",
    "%s м",
    "%s 码",
),
"NAV_DISTANCE_ETA": (
    "%s yd   %s",
    "%s m   %s",
    "%s м   %s",
    "%s 码   %s",
),
"TRACKER_WARN_NO_HANDLE": (
    "the tracker window has no drag handle; it cannot be moved",
    "la fenêtre de suivi n'a pas de poignée ; elle ne peut pas être déplacée",
    "у окна трекера нет области перетаскивания; его нельзя переместить",
    "追踪器窗口没有拖动区域；无法移动",
),
"TRACKER_WARN_RESIZE_FAILED": (
    "the tracker's corner grip could not start a resize; its size can still be set "
    "with /uq tracker width and /uq tracker height",
    "la poignée d'angle du suivi n'a pas pu lancer un redimensionnement ; sa taille "
    "reste réglable avec /uq tracker width et /uq tracker height",
    "угловой захват трекера не смог начать изменение размера; размер всё ещё можно "
    "задать через /uq tracker width и /uq tracker height",
    "追踪器的角落调整柄无法开始调整大小；仍可用 /uq tracker width 和 "
    "/uq tracker height 设置尺寸",
),
"TRACKER_WARN_NO_GRIP": (
    "the tracker window has no resize grip; its size can still be set with "
    "/uq tracker width and /uq tracker height",
    "la fenêtre de suivi n'a pas de poignée de redimensionnement ; sa taille reste "
    "réglable avec /uq tracker width et /uq tracker height",
    "у окна трекера нет захвата для изменения размера; размер всё ещё можно задать "
    "через /uq tracker width и /uq tracker height",
    "追踪器窗口没有调整大小的手柄；仍可用 /uq tracker width 和 "
    "/uq tracker height 设置尺寸",
),

# --- quest log buttons -------------------------------------------------------
"QUESTLOG_BUTTON_SHOW": ("Show", "Voir", "Показать", "显示"),
"QUESTLOG_BUTTON_TRACK": ("Track", "Suivre", "Следить", "追踪"),
"QUESTLOG_BUTTON_UNTRACK": ("Untrack", "Ne plus suivre", "Не следить", "取消追踪"),
"QUESTLOG_BUTTON_FOLLOW": ("Follow", "Suivre", "Следовать", "跟随"),
"QUESTLOG_LEVEL": ("Level %s", "Niveau %s", "Уровень %s", "等级 %s"),
"QUESTLOG_REWARD_XP": (
    "Experience: %s",
    "Experience : %s",
    "Опыт: %s",
    "经验: %s",
),
# Named faction first, then the signed amount -- the pair shares a narrow
# column with the experience row, so "Argent Dawn: +75" fits where
# "Reputation: +75 with Argent Dawn" would have run into the next column.
"QUESTLOG_REWARD_REPUTATION": (
    "%s: %s",
    "%s : %s",
    "%s: %s",
    "%s: %s",
),
"QUESTLOG_REWARD_REPUTATION_UNNAMED": (
    "Reputation: %s",
    "Reputation : %s",
    "Репутация: %s",
    "声望: %s",
),

# The per-quest language row in the detail pane's top-right corner. Each flag's
# tooltip is headed by the language's OWN name, which comes from UQ.languages
# and is therefore never translated here; these two lines say where that
# language's text comes from.
"QUESTLOG_FLAG_NATIVE": (
    "The text the server sent",
    "Le texte envoye par le serveur",
    "Текст, присланный сервером",
    "服务器发送的原文",
),
"QUESTLOG_FLAG_TRANSLATED": (
    "From the bundled quest data",
    "Depuis les donnees de quete fournies",
    "Из встроенных данных заданий",
    "来自内置任务数据",
),
"QUESTLOG_FLAG_ONLY_THIS_QUEST": (
    "This quest only; the others keep their setting.",
    "Cette quete seulement ; les autres gardent leur reglage.",
    "Только это задание; остальные сохранят настройку.",
    "仅此任务；其他任务保持原设置。",
),
"QUEST_COMPLETE_REWARDS": (
    "Rewards",
    "Récompenses",
    "Награды",
    "奖励",
),
"QUEST_COMPLETE_CHOOSE_REWARD": (
    "Choose your reward:",
    "Choisissez votre récompense :",
    "Выберите награду:",
    "选择你的奖励：",
),
"QUEST_COMPLETE_RECEIVE_REWARD": (
    "You will receive:",
    "Vous recevrez :",
    "Вы получите:",
    "你将获得：",
),
"DIALOGUE_NPC": (
    u"Quest giver",
    u"Donneur de quete",
    u"Задатель задания",
    u"任务发布者",
),
"DIALOGUE_CONVERSATION": (
    u"Conversation",
    u"Conversation",
    u"Разговор",
    u"对话",
),
# Cinematic card: the small gold line over the NPC's name on the wood band,
# and the kicker beside the "!" badge over the quest title.
"DIALOGUE_ROLE_QUEST_GIVER": (
    u"Quest Giver",
    u"Donneur de quete",
    u"Выдает задания",
    u"任务发布者",
),
"DIALOGUE_KICKER_QUEST": (
    u"Quest",
    u"Quete",
    u"Задание",
    u"任务",
),
"DIALOGUE_QUEST_LEVEL": (
    u"[%s] %s",
    u"[%s] %s",
    u"[%s] %s",
    u"[%s] %s",
),
"DIALOGUE_SCROLL_UP": (
    u"Up",
    u"Haut",
    u"Вверх",
    u"向上",
),
"DIALOGUE_SCROLL_DOWN": (
    u"Down",
    u"Bas",
    u"Вниз",
    u"向下",
),
"DIALOGUE_OBJECTIVES": (
    u"Objectives",
    u"Objectifs",
    u"Цели",
    u"任务目标",
),
"DIALOGUE_CHOOSE_REWARD": (
    u"Choose your reward",
    u"Choisissez votre recompense",
    u"Выберите награду",
    u"选择奖励",
),
"DIALOGUE_REWARDS": (
    u"Rewards",
    u"Recompenses",
    u"Награды",
    u"奖励",
),
"DIALOGUE_RECEIVE_REWARD": (
    u"You will receive",
    u"Vous recevrez",
    u"Вы получите",
    u"你将获得",
),
"DIALOGUE_REQUIRED_ITEM_COUNT": (
    u"%s: %d/%d",
    u"%s : %d/%d",
    u"%s: %d/%d",
    u"%s：%d/%d",
),
"DIALOGUE_REQUIRED_ITEM_NEED": (
    u"%s x%d",
    u"%s x%d",
    u"%s x%d",
    u"%s x%d",
),
"DIALOGUE_RECEIVE_MONEY": (
    u"You will receive: %s",
    u"Vous recevrez : %s",
    u"Вы получите: %s",
    u"你将获得：%s",
),
"DIALOGUE_ALSO_RECEIVE_MONEY": (
    u"You will also receive: %s",
    u"Vous recevrez aussi : %s",
    u"Вы также получите: %s",
    u"你还将获得：%s",
),
"DIALOGUE_ALSO_RECEIVE": (
    u"You will also receive",
    u"Vous recevrez aussi",
    u"Вы также получите",
    u"你还将获得",
),
"DIALOGUE_READY_TO_TURN_IN": (
    u"Ready to turn in",
    u"Prete a etre rendue",
    u"Можно сдавать",
    u"可以交付",
),
"DIALOGUE_ITEMS_MISSING": (
    u"Items still missing",
    u"Il manque encore des objets",
    u"Не хватает предметов",
    u"仍缺少物品",
),
"DIALOGUE_HINT_TURN_IN": (
    u"Click to turn in",
    u"Cliquez pour rendre la quete",
    u"Нажмите, чтобы сдать",
    u"点击交付任务",
),
"DIALOGUE_HINT_COME_BACK": (
    u"Come back with the missing items",
    u"Revenez avec les objets manquants",
    u"Возвращайтесь с недостающими предметами",
    u"带齐缺少的物品后再来",
),
"DIALOGUE_MONEY": (
    u"Money: %dg %ds %dc",
    u"Argent : %d o %d a %d c",
    u"Деньги: %dз %dс %dм",
    u"金钱：%d金 %d银 %d铜",
),
"DIALOGUE_CONTINUE": (
    u"Continue",
    u"Continuer",
    u"Продолжить",
    u"继续",
),
"DIALOGUE_BACK": (
    u"Back",
    u"Retour",
    u"Назад",
    u"返回",
),
"DIALOGUE_PAGE": (
    u"Page %d / %d",
    u"Page %d / %d",
    u"Страница %d / %d",
    u"第 %d / %d 页",
),
"DIALOGUE_REQUIRED_MONEY": (
    u"Required money",
    u"Argent requis",
    u"Требуется денег",
    u"所需金钱",
),
"DIALOGUE_SPELL_REWARD": (
    u"Spell or ability reward",
    u"Sort ou technique en recompense",
    u"Заклинание или способность в награду",
    u"法术或技能奖励",
),
"DIALOGUE_CHOICE_REQUIRED": (
    u"Choose one reward before completing the quest.",
    u"Choisissez une recompense avant de terminer la quete.",
    u"Выберите одну награду перед завершением задания.",
    u"完成任务前请选择一项奖励。",
),
"DIALOGUE_PICK_REWARD": (
    u"Choose a reward!",
    u"Choisissez une recompense !",
    u"Выберите награду!",
    u"请选择一项奖励!",
),
"DIALOGUE_ADVISOR_BEST": (
    u"Best upgrade",
    u"Meilleure amelioration",
    u"Лучшее улучшение",
    u"最佳提升",
),
"DIALOGUE_ADVISOR_SECOND": (
    u"Second upgrade",
    u"Seconde amelioration",
    u"Второе улучшение",
    u"次佳提升",
),
"DIALOGUE_ADVISOR_LOWER": (
    u"Below equipped item",
    u"Inferieur a l'objet equipe",
    u"Хуже надетого предмета",
    u"低于已装备物品",
),
"DIALOGUE_ADVISOR_VALUE": (
    u"Best vendor value",
    u"Meilleure valeur marchande",
    u"Лучшая цена у торговца",
    u"最高商店售价",
),
"DIALOGUE_COMPLETE": (
    u"Complete quest",
    u"Terminer la quete",
    u"Завершить задание",
    u"完成任务",
),
"DIALOGUE_BUTTON_ACCEPT": (
    u"Accept Quest",
    u"Accepter la quete",
    u"Принять задание",
    u"接受任务",
),
"DIALOGUE_BUTTON_COMPLETE": (
    u"Complete Quest",
    u"Terminer la quete",
    u"Завершить задание",
    u"完成任务",
),
# The Minimal theme's compact quest card: two short buttons, an inline
# objectives heading and a one-line reward summary.
"DIALOGUE_BUTTON_ACCEPT_SHORT": (
    u"Accept",
    u"Accepter",
    u"Принять",
    u"接受",
),
"DIALOGUE_BUTTON_COMPLETE_SHORT": (
    u"Complete",
    u"Terminer",
    u"Завершить",
    u"完成",
),
"DIALOGUE_BUTTON_DECLINE": (
    u"Decline",
    u"Refuser",
    u"Отказаться",
    u"拒绝",
),
"DIALOGUE_BUTTON_CANCEL": (
    u"Cancel",
    u"Annuler",
    u"Отмена",
    u"取消",
),
"DIALOGUE_KEY_SPACE": (
    u"Space",
    u"Espace",
    u"Пробел",
    u"空格",
),
"DIALOGUE_KEY_ESCAPE": (
    u"Esc",
    u"Echap",
    u"Esc",
    u"Esc",
),
"DIALOGUE_OBJECTIVES_INLINE": (
    u"Objectives:",
    u"Objectifs :",
    u"Цели:",
    u"任务目标：",
),
"DIALOGUE_REWARD_LINE": (
    u"Rewards: %s",
    u"Recompenses : %s",
    u"Награды: %s",
    u"奖励：%s",
),
"DIALOGUE_REWARD_SEPARATOR": (
    u"  ||  ",
    u"  ||  ",
    u"  ||  ",
    u"  ||  ",
),

# --- world map ---------------------------------------------------------------
"MAP_HINT_SHIFT_CLICK_CHOOSE": (
    "Shift-click to choose which quest is already done",
    "Maj+clic pour choisir la quête déjà terminée",
    "Shift+клик, чтобы выбрать, какое задание уже выполнено",
    "Shift+点击以选择哪个任务已完成",
),
"MAP_HINT_SHIFT_CLICK_MARK": (
    "Shift-click to mark as already done",
    "Maj+clic pour marquer comme déjà terminée",
    "Shift+клик, чтобы отметить как уже выполненное",
    "Shift+点击以标记为已完成",
),
"MAP_GIVER_MENU_MARK_ALL": (
    "Mark all as done",
    "Tout marquer comme terminé",
    "Отметить все как выполненные",
    "全部标记为已完成",
),

# --- NPC finder categories ---------------------------------------------------
"NPC_CATEGORY_TRAINER": ("Class Trainer", "Maître de classe", "Учитель класса", "职业训练师"),
"NPC_CATEGORY_AUCTIONEER": ("Auctioneer", "Commissaire-priseur", "Аукционист", "拍卖师"),
"NPC_CATEGORY_BANKER": ("Banker", "Banquier", "Банкир", "银行家"),
"NPC_CATEGORY_BATTLEMASTER": ("Battlemaster", "Maître de guerre", "Военачальник", "战场指挥官"),
"NPC_CATEGORY_FLIGHT": ("Flight Master", "Maître de vol", "Распорядитель полётов", "飞行管理员"),
"NPC_CATEGORY_INNKEEPER": ("Innkeeper", "Aubergiste", "Трактирщик", "旅店老板"),
"NPC_CATEGORY_MAILBOX": ("Mailbox", "Boîte aux lettres", "Почтовый ящик", "邮箱"),
"NPC_CATEGORY_MEETINGSTONE": ("Meeting Stone", "Pierre de rencontre", "Камень встреч", "集合石"),
"NPC_CATEGORY_REPAIR": ("Repair", "Réparation", "Ремонт", "修理"),
"NPC_CATEGORY_SPIRITHEALER": ("Spirit Healer", "Guérisseur des esprits", "Дух-целитель", "灵魂医者"),
"NPC_CATEGORY_STABLEMASTER": ("Stable Master", "Maître des écuries", "Смотритель стойл", "兽栏管理员"),
"NPC_CATEGORY_VENDOR": ("Vendor", "Marchand", "Торговец", "商人"),
"NPC_CATEGORY_INSTANCES": ("Dungeon entrances", "Entrees de donjons", "Входы в подземелья", "地下城入口"),
"NPC_CATEGORY_CHESTS": ("Chests & Treasures", "Coffres et trésors", "Сундуки и сокровища", "宝箱与财宝"),
"NPC_CATEGORY_HERBS": ("Herbs & Flowers", "Herbes et fleurs", "Травы и цветы", "草药与花卉"),
"NPC_CATEGORY_MINES": ("Mines & Ores", "Mines et minerais", "Жилы и руда", "矿脉与矿石"),
"NPC_CATEGORY_FISH": ("Fishing Pools", "Bancs de poissons", "Рыбные места", "钓鱼点"),
"NPC_CATEGORY_RARES": ("Rare/Elite/Boss", "Rare/Elite/Boss", "Редкие/элитные/боссы", "稀有/精英/首领"),
"NPC_DETAIL_SKILL": ("(skill %s)", "(compétence %s)", "(навык %s)", "（技能 %s）"),
"NPC_DETAIL_LEVEL": ("(level %s)", "(niveau %s)", "(уровень %s)", "（等级 %s）"),
"NPC_INSTANCE_LEVELS": ("Level %s-%s", "Niveau %s-%s", "Уровень %s-%s", "等级 %s-%s"),
"NPC_INSTANCE_ENTRY": ("Requires level %s", "Niveau requis : %s", "Требуется уровень %s", "需要等级 %s"),
"NPC_RARE_REMOVE_HINT": (
    "Right-click to remove from the map and alerts",
    "Clic droit pour retirer de la carte et des alertes",
    "Щелкните правой кнопкой, чтобы убрать с карты и из оповещений",
    "右键点击以从地图和提醒中移除",
),
"NPC_RARE_REMOVE_ACTION": (
    "Remove from map and alerts",
    "Retirer de la carte et des alertes",
    "Убрать с карты и из оповещений",
    "从地图和提醒中移除",
),
# --- dungeon quests window (Quest/DungeonWindow.lua) -------------------------
"DUNGEON_TITLE": (
    "Dungeon quests",
    "Quetes de donjon",
    "Задания подземелий",
    "地下城任务",
),
"DUNGEON_TAB_DUNGEONS": (
    "Dungeons",
    "Donjons",
    "Подземелья",
    "地下城",
),
"DUNGEON_TAB_RAIDS": (
    "Raids",
    "Raids",
    "Рейды",
    "团队副本",
),
"DUNGEON_SHOW_ON_MAP": (
    "Show on map",
    "Voir sur la carte",
    "На карте",
    "在地图上显示",
),
"DUNGEON_MARKER_HINT": (
    "<Click to show quests>",
    "<Cliquez pour afficher les quetes>",
    "<Щелкните, чтобы показать задания>",
    "<点击以显示任务>",
),
"DUNGEON_QUESTS_DONE": (
    "Quests done",
    "Quetes terminees",
    "Выполнено заданий",
    "已完成任务",
),
"DUNGEON_EMPTY": (
    "No quest here for your character",
    "Aucune quete ici pour votre personnage",
    "Здесь нет заданий для вашего персонажа",
    "这里没有适合你角色的任务",
),
"DUNGEON_STATUS_READY": (
    "Turn in",
    "A rendre",
    "Сдать",
    "可交任务",
),
"DUNGEON_STATUS_ACTIVE": (
    "In your log",
    "Dans le journal",
    "В журнале",
    "已接受",
),
"DUNGEON_STATUS_AVAILABLE": (
    "Available",
    "Disponible",
    "Доступно",
    "可接受",
),
"DUNGEON_STATUS_ITEM": (
    "Starts from an item",
    "Debute par un objet",
    "Начинается с предмета",
    "由物品开始",
),
"DUNGEON_STATUS_LOCKED": (
    "Earlier quest needed",
    "Quete precedente requise",
    "Нужно другое задание",
    "需要前置任务",
),
"DUNGEON_STATUS_LEVEL": (
    "From level %s",
    "Des le niveau %s",
    "С уровня %s",
    "需要等级 %s",
),
"DUNGEON_STATUS_SKILL": (
    "Profession needed",
    "Metier requis",
    "Нужна профессия",
    "需要专业技能",
),
"DUNGEON_STATUS_CLOSED": (
    "Not offered",
    "Non proposee",
    "Не предлагается",
    "无法接受",
),
"DUNGEON_STATUS_DONE": (
    "Done",
    "Terminee",
    "Выполнено",
    "已完成",
),
"DUNGEON_PLACE": (
    "%s, %s (%s, %s)",
    "%s, %s (%s, %s)",
    "%s, %s (%s, %s)",
    "%s，%s（%s, %s）",
),
"DUNGEON_LABEL_START": (
    "Starts",
    "Debut",
    "Начало",
    "起始",
),
"DUNGEON_LABEL_START_AND_END": (
    "Starts and ends",
    "Debut et fin",
    "Начало и сдача",
    "起始和交付",
),
"DUNGEON_LABEL_END": (
    "Turn in",
    "A rendre",
    "Сдать",
    "交付",
),
"DUNGEON_LABEL_ORDER": (
    "Do in order",
    "Dans l'ordre",
    "По порядку",
    "按顺序",
),
"DUNGEON_LABEL_NOW": (
    "What to do now",
    "A faire maintenant",
    "Что делать сейчас",
    "现在要做的",
),
"DUNGEON_STATUS_NOT_TAKEN": (
    "Not taken yet",
    "Pas encore prise",
    "Ещё не взято",
    "尚未接取",
),
"DUNGEON_STATUS_TAKE": (
    "Take it in: %s",
    "A prendre : %s",
    "Взять: %s",
    "接取地点：%s",
),
"DUNGEON_STATUS_FIRST": (
    "First: %s",
    "D'abord : %s",
    "Сначала: %s",
    "先完成：%s",
),
"DUNGEON_DO_TAKE": (
    "You do not have this quest yet. Take it from %s.",
    "Vous n'avez pas encore cette quete. Prenez-la ici : %s.",
    "У вас ещё нет этого задания. Где взять: %s.",
    "你还没有这个任务。接取：%s。",
),
"DUNGEON_DO_TAKE_FIRST": (
    "First take \"%s\" from %s.",
    "Prenez d'abord \"%s\" ici : %s.",
    "Сначала возьмите \"%s\". Где: %s.",
    "先接取“%s”：%s。",
),
"DUNGEON_DO_LEVEL": (
    "Reach level %s, then take this quest from %s.",
    "Atteignez le niveau %s, puis prenez cette quete ici : %s.",
    "Достигните уровня %s, затем возьмите задание. Где: %s.",
    "达到 %s 级后接取此任务：%s。",
),
"DUNGEON_DO_LEVEL_FIRST": (
    "Reach level %s, then take \"%s\" from %s.",
    "Atteignez le niveau %s, puis prenez \"%s\" ici : %s.",
    "Достигните уровня %s, затем возьмите \"%s\". Где: %s.",
    "达到 %s 级后接取“%s”：%s。",
),
"DUNGEON_DO_ITEM": (
    "You do not have this quest yet. Find the item that starts it: %s.",
    "Vous n'avez pas encore cette quete. Trouvez l'objet qui la debute : %s.",
    "У вас ещё нет этого задания. Найдите предмет, с которого оно начинается: %s.",
    "你还没有这个任务。找到开始任务的物品：%s。",
),
"DUNGEON_DO_ITEM_FIRST": (
    "First find the item that starts \"%s\": %s.",
    "Trouvez d'abord l'objet qui debute \"%s\" : %s.",
    "Сначала найдите предмет для \"%s\": %s.",
    "先找到开始“%s”的物品：%s。",
),
"DUNGEON_DO_WORK": (
    "You have this quest. Do its goal here: %s.",
    "Vous avez cette quete. Faites son objectif ici : %s.",
    "Это задание у вас есть. Где выполнять: %s.",
    "你已接受此任务。前往完成目标：%s。",
),
"DUNGEON_DO_WORK_FIRST": (
    "First finish \"%s\", already in your quest log. Go here: %s.",
    "Finissez d'abord \"%s\", deja dans votre journal. Allez ici : %s.",
    "Сначала завершите \"%s\", оно уже в журнале. Где: %s.",
    "先完成任务日志中的“%s”。前往：%s。",
),
"DUNGEON_DO_WORK_ANYWHERE": (
    "You have this quest. Do its goal below.",
    "Vous avez cette quete. Faites l'objectif ci-dessous.",
    "Это задание у вас есть. Выполните цель ниже.",
    "你已接受此任务。完成下面的目标。",
),
"DUNGEON_DO_HAND": (
    "The goal is done! Hand it in to %s.",
    "L'objectif est fini ! Rendez la quete ici : %s.",
    "Цель выполнена! Сдайте задание. Где: %s.",
    "目标已完成！交任务：%s。",
),
"DUNGEON_DO_HAND_FIRST": (
    "First hand in \"%s\" to %s.",
    "Rendez d'abord \"%s\" ici : %s.",
    "Сначала сдайте \"%s\". Где: %s.",
    "先交任务“%s”：%s。",
),
"DUNGEON_DO_FIRST": (
    "First do this quest: \"%s\".",
    "Faites d'abord cette quete : \"%s\".",
    "Сначала выполните задание \"%s\".",
    "先完成任务“%s”。",
),
"DUNGEON_DO_LOCKED": (
    "Another quest comes first, but it is not known which one.",
    "Une autre quete vient avant, mais on ne sait pas laquelle.",
    "Сначала нужно другое задание, но неизвестно какое.",
    "需要先完成另一个任务，但不清楚是哪一个。",
),
"DUNGEON_DO_SKILL": (
    "Learn the profession this quest needs first.",
    "Apprenez d'abord le metier demande par cette quete.",
    "Сначала изучите нужную профессию.",
    "先学习此任务需要的专业技能。",
),
"DUNGEON_DO_CLOSED": (
    "This quest is not offered to you.",
    "Cette quete ne vous est pas proposee.",
    "Это задание вам не предлагается.",
    "你无法接取此任务。",
),
"DUNGEON_DO_DONE": (
    "You have already done this quest.",
    "Vous avez deja fait cette quete.",
    "Вы уже выполнили это задание.",
    "你已经完成了这个任务。",
),
"DUNGEON_DO_UNKNOWN": (
    "Where to go for this quest is not known.",
    "On ne sait pas ou aller pour cette quete.",
    "Неизвестно, куда идти за этим заданием.",
    "不清楚此任务的地点。",
),
"GUIDE_TAKE": (
    "Take the quest: %s",
    "Prendre la quete : %s",
    "Взять задание: %s",
    "接取任务：%s",
),
"GUIDE_ITEM": (
    "Find: %s",
    "Trouver : %s",
    "Найти: %s",
    "找到：%s",
),
"GUIDE_HAND": (
    "Hand in the quest: %s",
    "Rendre la quete : %s",
    "Сдать задание: %s",
    "交任务：%s",
),
"GUIDE_WORK": (
    "Do the goal here",
    "Objectif a faire ici",
    "Выполнить цель здесь",
    "在此完成目标",
),
"GUIDE_ENTER": (
    "Go in: %s",
    "Entrer : %s",
    "Вход: %s",
    "进入：%s",
),
"GUIDE_REMOVE_HINT": (
    "<Click to remove this mark>",
    "<Cliquez pour retirer ce repere>",
    "<Щелкните, чтобы убрать метку>",
    "<点击以移除此标记>",
),
"DUNGEON_LABEL_GOAL": (
    "Goal",
    "Objectif",
    "Цель",
    "目标",
),
"DUNGEON_LABEL_REWARDS": (
    "Rewards",
    "Recompenses",
    "Награды",
    "奖励",
),
"DUNGEON_LABEL_CHOICE": (
    "Choose one",
    "Un au choix",
    "На выбор",
    "任选其一",
),
"DUNGEON_REWARD_LOADING": (
    "Loading item...",
    "Chargement de l'objet...",
    "Загрузка предмета...",
    "正在加载物品...",
),
"DUNGEON_EMPTY_SHORT": (
    "No quest for you",
    "Aucune quete pour vous",
    "Нет заданий для вас",
    "没有适合你的任务",
),
"NPC_LOOT_HINT": (
    "<Click to show loot>",
    "<Cliquez pour afficher le butin>",
    "<Щелкните, чтобы показать добычу>",
    "<点击以显示掉落物品>",
),
"NPC_LOOT_NONE": (
    "No uncommon or better loot",
    "Aucun butin inhabituel ou meilleur",
    "Нет необычной или лучшей добычи",
    "没有优秀或更好的掉落物品",
),
"NPC_LOOT_PAGE": ("%s / %s", "%s / %s", "%s / %s", "%s / %s"),
"NPC_LOOT_LOADING": (
    "Loading %s more items...",
    "Chargement de %s objets de plus...",
    "Загрузка еще %s предметов...",
    "正在加载另外 %s 件物品...",
),"NPC_LOOT_UNKNOWN": (
    "%s items unknown to the game client",
    "%s objets inconnus du client",
    "%s предметов неизвестны клиенту",
    "%s 件物品客户端未知",
),
"NPC_RARE_REMOVED": (
    "%s removed from the map and proximity alerts",
    "%s retire de la carte et des alertes de proximite",
    "%s убран с карты и из оповещений о приближении",
    "%s 已从地图和接近提醒中移除",
),

# --- raid marks --------------------------------------------------------------
"MARK_STAR": ("star", "étoile", "звезда", "星星"),
"MARK_CIRCLE": ("circle", "cercle", "круг", "圆圈"),
"MARK_DIAMOND": ("diamond", "losange", "ромб", "菱形"),
"MARK_TRIANGLE": ("triangle", "triangle", "треугольник", "三角"),
"MARK_MOON": ("moon", "lune", "полумесяц", "月亮"),
"MARK_SQUARE": ("square", "carré", "квадрат", "方块"),
"MARK_CROSS": ("cross", "croix", "крест", "十字"),
"MARK_SKULL": ("skull", "crâne", "череп", "骷髅"),
"MARK_UNNAMED": ("mark %s", "marque %s", "метка %s", "标记 %s"),
"MARKS_WARN_REFUSED": (
    "raid marks are not being accepted -- see /uq marks",
    "les marques de raid ne sont pas acceptées -- voir /uq marks",
    "метки рейда не принимаются -- см. /uq marks",
    "团队标记未被接受 -- 见 /uq marks",
),

# --- main quest / reveal on map ----------------------------------------------
"MAINQUEST_NOW_FOLLOWING": ("following %s", "suivi de %s", "следуем за %s", "正在跟随 %s"),
"TRACKER_FOLLOWING": ("Following", "Suivi", "Слежение", "跟随中"),
"REVEAL_NO_QUEST_ID": (
    "'%s' has no resolved quest id, so it cannot be shown on the map",
    "'%s' n'a pas d'identifiant de quête résolu, elle ne peut pas être montrée sur la carte",
    "у «%s» нет определённого идентификатора задания, поэтому его нельзя показать на карте",
    "“%s”没有解析出的任务 ID，因此无法在地图上显示",
),
"REVEAL_TURN_IN_ZONE_OPENED": (
    "'%s': hand it in in %s -- opened that zone's map",
    "'%s' : à rendre en %s -- la carte de cette zone a été ouverte",
    "«%s»: сдать в %s -- открыта карта этой зоны",
    "“%s”：请在 %s 交任务 -- 已打开该区域的地图",
),
"REVEAL_OBJECTIVES_ZONE_OPENED": (
    "'%s': its objectives are in %s -- opened that zone's map",
    "'%s' : ses objectifs sont en %s -- la carte de cette zone a été ouverte",
    "«%s»: цели находятся в %s -- открыта карта этой зоны",
    "“%s”：其目标位于 %s -- 已打开该区域的地图",
),
"REVEAL_TURN_IN_NOT_DRAWN": (
    "'%s': hand it in in %s -- the zone already on the map, but nothing is drawn "
    "for it there (hidden from the map?)",
    "'%s' : à rendre en %s -- la zone déjà affichée, mais rien n'y est dessiné "
    "pour elle (masquée de la carte ?)",
    "«%s»: сдать в %s -- эта зона уже открыта на карте, но ничего для него "
    "там не отрисовано (скрыто с карты?)",
    "“%s”：请在 %s 交任务 -- 地图已显示该区域，但那里没有为它绘制任何标记"
    "（已从地图隐藏？）",
),
"REVEAL_OBJECTIVES_NOT_DRAWN": (
    "'%s': its objectives are in %s -- the zone already on the map, but nothing is "
    "drawn for them there (hidden from the map?)",
    "'%s' : ses objectifs sont en %s -- la zone déjà affichée, mais rien n'y est "
    "dessiné pour eux (masqués de la carte ?)",
    "«%s»: цели находятся в %s -- эта зона уже открыта на карте, но "
    "ничего для них там не отрисовано (скрыто с карты?)",
    "“%s”：其目标位于 %s -- 地图已显示该区域，但那里没有为它们绘制任何标记"
    "（已从地图隐藏？）",
),
"REVEAL_TURN_IN_ELSEWHERE": (
    "'%s': hand it in in %s -- not the zone currently shown on the map, so nothing "
    "could be flashed there",
    "'%s' : à rendre en %s -- ce n'est pas la zone affichée sur la carte, rien n'a "
    "donc pu y être mis en évidence",
    "«%s»: сдать в %s -- это не та зона, что открыта на карте, поэтому подсветить "
    "там нечего",
    "“%s”：请在 %s 交任务 -- 这不是当前地图显示的区域，因此无法在此高亮",
),
"REVEAL_OBJECTIVES_ELSEWHERE": (
    "'%s': its objectives are in %s -- not the zone currently shown on the map, so "
    "nothing could be flashed there",
    "'%s' : ses objectifs sont en %s -- ce n'est pas la zone affichée sur la carte, "
    "rien n'a donc pu y être mis en évidence",
    "«%s»: цели находятся в %s -- это не та зона, что открыта на карте, поэтому "
    "подсветить там нечего",
    "“%s”：其目标位于 %s -- 这不是当前地图显示的区域，因此无法在此高亮",
),

# --- HUD waypoint ------------------------------------------------------------
"WAYPOINT_DISTANCE_YARDS": ("%s yd", "%s m", "%s м", "%s 码"),
"WAYPOINT_DISTANCE_KILOYARDS": ("%s k", "%s k", "%s тыс.", "%s 千"),

# --- world scan failures -----------------------------------------------------
"WORLDSCAN_NO_WORLDFRAME": (
    "WorldFrame is not reachable as an object",
    "WorldFrame n'est pas accessible en tant qu'objet",
    "WorldFrame недоступен как объект",
    "无法将 WorldFrame 作为对象访问",
),
"WORLDSCAN_NO_CHILD_COUNT": (
    "WorldFrame did not answer GetNumChildren",
    "WorldFrame n'a pas répondu à GetNumChildren",
    "WorldFrame не ответил на GetNumChildren",
    "WorldFrame 未响应 GetNumChildren",
),
"WORLDSCAN_NO_CHILDREN": (
    "WorldFrame did not answer GetChildren",
    "WorldFrame n'a pas répondu à GetChildren",
    "WorldFrame не ответил на GetChildren",
    "WorldFrame 未响应 GetChildren",
),

# --- core infrastructure warnings --------------------------------------------
"CONFIG_SCHEMA_RESET": (
    "saved settings were written by schema %s; resetting to schema %s",
    "les réglages enregistrés ont été écrits par le schéma %s ; réinitialisation "
    "au schéma %s",
    "сохранённые настройки записаны схемой %s; сброс к схеме %s",
    "已保存的设置由架构 %s 写入；正在重置为架构 %s",
),
"CONFIG_UNSUPPORTED_VALUE": (
    "refused to persist an unsupported value for %s",
    "refus d'enregistrer une valeur non prise en charge pour %s",
    "отказано в сохранении неподдерживаемого значения для %s",
    "拒绝为 %s 保存不受支持的值",
),
"CONFIG_SECTION_FULL": (
    "section %s is full; entry not stored",
    "la section %s est pleine ; entrée non enregistrée",
    "раздел %s заполнен; запись не сохранена",
    "分区 %s 已满；条目未保存",
),
"DRIVER_JOB_DISABLED": (
    "job %s disabled after repeated failures",
    "tâche %s désactivée après des échecs répétés",
    "задача %s отключена после повторных сбоев",
    "任务 %s 因反复失败而被停用",
),
"DRIVER_NO_FRAME": (
    "could not create the shared driver frame; periodic work is disabled",
    "impossible de créer le cadre de pilotage partagé ; le travail périodique est désactivé",
    "не удалось создать общий кадр драйвера; периодические задачи отключены",
    "无法创建共享驱动框体；周期性任务已停用",
),
"EVENTS_NO_FRAME": (
    "could not create the event frame; UnrealQuest will rely on polling alone",
    "impossible de créer le cadre d'événements ; UnrealQuest s'appuiera uniquement "
    "sur le sondage",
    "не удалось создать кадр событий; UnrealQuest будет полагаться только на опрос",
    "无法创建事件框体；UnrealQuest 将仅依赖轮询",
),

# --- bootstrap ---------------------------------------------------------------
"BOOT_LOADED": (
    "v%s loaded. /uq for status.",
    "v%s chargé. /uq pour l'état.",
    "v%s загружен. /uq для статуса.",
    "v%s 已加载。输入 /uq 查看状态。",
),
"BOOT_MODULE_INIT_FAILED": (
    "%s failed to initialize: %s",
    "Échec de l'initialisation de %s : %s",
    "Не удалось инициализировать %s: %s",
    "%s 初始化失败：%s",
),
"BOOT_MODULE_ENABLE_FAILED": (
    "%s failed to enable: %s",
    "Échec de l'activation de %s : %s",
    "Не удалось включить %s: %s",
    "%s 启用失败：%s",
),
})

# --- settings page -----------------------------------------------------------
STRINGS.update({
# The rows of the touch settings window (Core/SettingsTouch.lua).
"SETTINGS_TOUCH_TRACKER": ("Quest tracker", "Suivi des quêtes", "Список заданий", "任务追踪"),
"SETTINGS_TOUCH_COMPACT_NOTE": (
    "Your followed quest only. Off: every quest of the zone, with scrolling.",
    "La quête suivie seule. Non : toutes les quêtes de la zone, à faire défiler.",
    "Только отслеживаемое задание. Выкл.: все задания зоны с прокруткой.",
    "仅显示正在跟随的任务。关闭后滚动显示本区域所有任务。",
),
"SETTINGS_TOUCH_RARE": (
    "Rare alert", "Alerte de rares", "Оповещение о редких существах", "稀有提醒"),
"SETTINGS_TOUCH_AREAS_NOTE": (
    "Quest objectives drawn as areas on the world map.",
    "Objectifs de quête affichés en zones sur la carte du monde.",
    "Цели заданий показаны областями на карте мира.",
    "在世界地图上以区域显示任务目标。",
),
"SETTINGS_TOUCH_DOTS_NOTE": (
    "Quest objectives drawn as dots on the world map.",
    "Objectifs de quête affichés en points sur la carte du monde.",
    "Цели заданий показаны точками на карте мира.",
    "在世界地图上以圆点显示任务目标。",
),
"SETTINGS_TOUCH_MINIMAP": ("Minimap", "Minicarte", "Мини-карта", "小地图"),
"SETTINGS_TOUCH_MARKERS": (
    "Navigator and icons", "Navigateur et icônes", "Навигатор и значки", "导航与图标"),
"SETTINGS_TOUCH_QUESTS": (
    "Quests and sharing", "Quêtes et partage", "Задания и объявления", "任务与通报"),
"SETTINGS_TOUCH_IMPORT": ("Import", "Importer", "Импорт", "导入"),
"SETTINGS_TOUCH_ZONES": (
    "Matching zones", "Zones correspondantes", "Подходящие зоны", "匹配的区域"),
"SETTINGS_TOUCH_PAGE": (
    "Page %s / %s", "Page %s / %s", "Страница %s / %s", "第 %s 页 / 共 %s 页"),
"SETTINGS_TOUCH_TYPE_HINT": (
    "Tap to type", "Touchez pour écrire", "Нажмите для ввода", "点击输入"),
"SETTINGS_TAB_GENERAL": ("General", "General", "Общие", "常规"),
"SETTINGS_TAB_DIALOGUE": (
    u"Quest dialogue", u"Dialogue de quete", u"Диалог заданий", u"任务对话"),
"SETTINGS_DIALOGUE_THEME": (
    u"Dialogue theme", u"Theme du dialogue", u"Тема диалога", u"对话主题"),
"SETTINGS_TAB_MOB_TRACKING": (
    "Mob tracking", "Suivi des creatures", "Отслеживание существ", "生物追踪"),
"SETTINGS_MOB_HEADING": (
    "Search and track mobs", "Rechercher et suivre des creatures",
    "Поиск и отслеживание существ", "搜索并追踪生物"),
"SETTINGS_MOB_DESCRIPTION": (
    u"Search creatures by name. The tracked one shows on the maps with an arrow.",
    u"Cherchez une creature par nom. Celle suivie apparait sur les cartes avec une fleche.",
    u"Ищите существ по имени. Отслеживаемое видно на картах, к нему ведет стрелка.",
    u"按名称搜索生物。追踪的生物显示在地图上，并有箭头指引。",
),
"SETTINGS_MOB_NAME_SEARCH": ("Creature name", "Nom de la creature", "Имя существа", "生物名称"),
"SETTINGS_MOB_ZONE_SEARCH": ("Zone", "Zone", "Зона", "区域"),
"SETTINGS_MOB_READY": (
    "Enter a name, or search with an empty field to browse all mobs.",
    "Saisissez un nom, ou laissez le champ vide pour voir toutes les creatures.",
    "Введите имя или оставьте поле пустым, чтобы просмотреть всех существ.",
    "输入名称，或留空搜索以浏览所有生物。",
),
"SETTINGS_MOB_RESULTS": (
    "%s results - page %s/%s - %s tracked",
    "%s resultats - page %s/%s - %s suivis",
    "%s результатов - страница %s/%s - отслеживается: %s",
    "%s 个结果 - 第 %s/%s 页 - 已追踪 %s 个",
),
"SETTINGS_MOB_TRACKED_ROW": (
    "Tracked: %s",
    "Suivie : %s",
    "\u041e\u0442\u0441\u043b\u0435\u0436\u0438\u0432\u0430\u0435\u0442\u0441\u044f: %s",
    "\u5df2\u8ffd\u8e2a\uff1a%s",
),
"SETTINGS_MOB_TRACKED_ROW_ZONE": (
    "Tracked: %s - %s",
    "Suivie : %s - %s",
    "\u041e\u0442\u0441\u043b\u0435\u0436\u0438\u0432\u0430\u0435\u0442\u0441\u044f: %s - %s",
    "\u5df2\u8ffd\u8e2a\uff1a%s - %s",
),
"SETTINGS_MOB_PREVIOUS": ("Previous", "Precedent", "Назад", "上一页"),
"SETTINGS_MOB_NEXT": ("Next", "Suivant", "Далее", "下一页"),
"NPC_CATEGORY_TRACKED_MOB": (
    "Tracked mob", "Creature suivie", "Отслеживаемое существо", "已追踪生物"),
"SETTINGS_TRACKER_OPACITY": (
    "Background opacity", "Opacité du fond", "Непрозрачность фона", "背景不透明度"),
"SETTINGS_TRACKER_CURRENT_ZONE": (
    "Only show quests from the current zone",
    "N'afficher que les quêtes de la zone actuelle",
    "Показывать только задания текущей зоны",
    "仅显示当前区域的任务",
),
"SETTINGS_TRACKER_HOLD_MOVE": (
    "Hold to move tracker and arrows",
    "Maintenir : deplacer suivi/fleches",
    "Удержание: трекер и стрелки",
    "按住移动追踪器和箭头",
),
"SETTINGS_TRACKER_MOBILE_COMPACT": (
    "Compact quest tracker",
    "Suivi des quetes compact",
    "Компактный список заданий",
    "简洁任务追踪",
),
"HOLD_MOVE_ARROW_HINT": (
    "Drag to move the arrow, tap to finish",
    "Glissez pour deplacer la fleche, touchez pour terminer",
    "Перетащите стрелку, нажмите для завершения",
    "拖动以移动箭头，点击完成",
),
"HOLD_MOVE_TIMER_HINT": (
    "Drag to move the quest timer, tap to finish",
    "Glissez pour deplacer le chrono, touchez pour terminer",
    "Перетащите таймер, нажмите для завершения",
    "拖动以移动任务计时器，点击完成",
),
"SETTINGS_HEADING_WORLD_MAP": ("World map", "Carte du monde", "Карта мира", "世界地图"),
"SETTINGS_MAP_OBJECTIVE_STYLE": (
    "Show quest objectives as:",
    "Afficher les objectifs de quête en :",
    "Показывать цели заданий как:",
    "任务目标显示方式：",
),
"SETTINGS_MAP_STYLE_DOTS": ("Dots", "Points", "Точки", "圆点"),
"SETTINGS_MAP_STYLE_AREAS": ("Areas", "Zones", "Области", "区域"),
"SETTINGS_MAP_SHOW_ALL_AREAS": (
    "Show all areas", "Afficher toutes les zones",
    "Показывать все области", "显示所有区域"),
"SETTINGS_MAP_HIDE_ON_MOVE": (
    "Hide markers while dragging the map",
    "Masquer les marqueurs en deplacant la carte",
    "Скрывать маркеры при перемещении карты",
    "拖动地图时隐藏标记",
),
"SETTINGS_MAP_DOT_SIZE": (
    "World map dot size", "Taille des points sur la carte",
    "Размер точек на карте мира", "世界地图圆点大小"),
"SETTINGS_MINIMAP_DOT_SIZE": (
    "Minimap dot size", "Taille des points sur la mini-carte",
    "Размер точек на миникарте", "小地图圆点大小"),
"SETTINGS_MAP_CLUSTER": (
    "Describe overlapping map markers together",
    "Décrire ensemble les marqueurs superposés",
    "Описывать перекрывающиеся маркеры вместе",
    "将重叠的地图标记一并说明",
),
"SETTINGS_NAVIGATOR": (
    "Show quest navigator",
    "Afficher le navigateur",
    "Показывать навигатор",
    "显示任务导航",
),
"SETTINGS_MOB_NAVIGATOR": (
    "Show tracked mob navigator",
    "Afficher le navigateur de creature",
    "Показывать навигатор существ",
    "显示生物导航",
),
"SETTINGS_MAP_CLUSTER_NOTE": (
    "Markers whose icons touch cannot be hovered apart; this lists them all.",
    "Les marqueurs dont les icônes se touchent ne peuvent pas être survolés "
    "séparément ; ceci les liste tous.",
    "Маркеры с соприкасающимися значками нельзя навести по отдельности; "
    "это перечисляет их все.",
    "图标相接的标记无法分别悬停；此选项会将它们全部列出。",
),
"SETTINGS_LOW_LEVEL_QUESTS": (
    "Show low-level quests",
    "Afficher les quetes de bas niveau",
    "Показывать задания низкого уровня",
    "显示低等级任务",
),
"SETTINGS_HIDE_PROFESSION_QUESTS": (
    "Hide profession quests for professions you have not learned",
    "Masquer les quetes des metiers que vous n'avez pas appris",
    "Скрывать задания профессий, которые вы не изучили",
    "隐藏未学习专业的专业任务",
),
"SETTINGS_TRANSLATE_QUEST_TITLES": (
    "Translate quest text",
    "Traduire le texte des quetes",
    "Переводить текст заданий",
    "翻译任务文本",
),
"SETTINGS_IMMERSIVE_DIALOGUE": (
    u"Immersive quest dialogue",
    u"Dialogue de quete immersif",
    u"Иммерсивный диалог заданий",
    u"沉浸式任务对话",
),
"SETTINGS_DIALOGUE_THEME_PARCHMENT": (
    u"Parchment",
    u"Parchemin",
    u"Пергамент",
    u"羊皮纸",
),
"SETTINGS_DIALOGUE_THEME_MINIMAL": (
    u"Minimal",
    u"Minimal",
    u"Минимализм",
    u"极简",
),
"SETTINGS_DIALOGUE_THEME_HORDE_LIGHT": (
    u"Horde light",
    u"Horde claire",
    u"Орда (светлая)",
    u"浅色部落",
),
"SETTINGS_DIALOGUE_THEME_ALLIANCE_LIGHT": (
    u"Alliance light",
    u"Alliance claire",
    u"Альянс (светлый)",
    u"浅色联盟",
),
"SETTINGS_DIALOGUE_THEME_ALLIANCE": (
    u"Alliance",
    u"Alliance",
    u"Альянс",
    u"联盟",
),
"SETTINGS_DIALOGUE_THEME_HORDE": (
    u"Horde",
    u"Horde",
    u"Орда",
    u"部落",
),
"SETTINGS_IMMERSIVE_DIALOGUE_ALL_NPCS": (
    u"Immersive dialogue for every NPC, not only quest givers",
    u"Dialogue immersif pour tous les PNJ, pas seulement les donneurs de quetes",
    u"Иммерсивный диалог для всех NPC, а не только для квестодателей",
    u"所有NPC都使用沉浸式对话，而不仅是任务发布者",
),
"SETTINGS_DIALOGUE_KEYBOARD": (
    u"Keyboard control during the dialogue",
    u"Controle au clavier pendant le dialogue",
    u"Управление с клавиатуры во время диалога",
    u"对话期间使用键盘控制",
),
"SETTINGS_DIALOGUE_KEYBOARD_NOTE": (
    u"Space: continue or accept. Esc: close.",
    u"Espace : continuer ou accepter. Echap : fermer.",
    u"Пробел - далее или принять, Esc - закрыть.",
    u"空格继续或接受，Esc关闭。",
),
"SETTINGS_DIALOGUE_AUTO_QUEST": (
    u"Auto accept and complete quests",
    u"Accepter et rendre les quetes automatiquement",
    u"Автоматически принимать и сдавать задания",
    u"自动接受和完成任务",
),
"SETTINGS_DIALOGUE_AUTO_QUEST_NOTE": (
    u"You still pick reward choices.",
    u"Vous choisissez toujours la recompense.",
    u"Награду на выбор вы берете сами.",
    u"可选奖励仍由你挑选。",
),
"SETTINGS_DIALOGUE_HIDE_INTERFACE": (
    u"Hide the interface during the dialogue",
    u"Masquer l'interface pendant le dialogue",
    u"Скрывать интерфейс во время диалога",
    u"对话期间隐藏界面",
),
"SETTINGS_TRACKER_HIDE_UNSTARTED": (
    "Auto-collapse quests until progress starts",
    "Replier automatiquement les quetes sans progression",
    "Автоматически сворачивать задания без прогресса",
    "自动折叠尚无进度的任务",
),
"SETTINGS_TRACKER_PROGRESS_BAR": (
    "Show objective progress bars",
    "Afficher les barres de progression des objectifs",
    "Показывать полосы прогресса заданий",
    "显示目标进度条",
),
"SETTINGS_TRACKER_NEAREST_FIRST": (
    "Nearest quests first",
    "Quetes les plus proches en premier",
    "Сначала ближайшие задания",
    "最近的任务优先",
),
"SETTINGS_MINIMAP_CLAMP": (
    "Clamp off-view minimap markers to the edge",
    "Marqueurs mini-carte hors champ collés au bord",
    "Прижимать к краю миникарты маркеры вне обзора",
    "将视野外的小地图标记固定在边缘",
),
"SETTINGS_MINIMAP_CLAMP_NOTE": (
    "Off hides distant \"!\" and \"?\" markers instead of pinning them to the border.",
    "Désactivé, les marqueurs \"!\" et \"?\" lointains sont masqués au lieu d'être "
    "collés au bord.",
    "При выключении далёкие маркеры «!» и «?» скрываются, а не прижимаются к краю.",
    "关闭时将隐藏远处的“!”和“?”标记，而不是把它们固定在边框上。",
),
"SETTINGS_MINIMAP_ARROW_TOP": (
    "Keep the player arrow above minimap markers",
    "Garder la fleche du joueur au-dessus des marqueurs",
    "Стрелка игрока поверх меток миникарты",
    "保持玩家箭头显示在小地图标记上方",
),
"SETTINGS_ANNOUNCE_PARTY": (
    "Objectives in party chat",
    "Objectifs en chat de groupe",
    "Цели в чат группы",
    "在小队频道播报目标",
),
"SETTINGS_ANNOUNCE_COMPLETE_ONLY": (
    "Completed objectives only",
    "Objectifs termines seuls",
    "Только выполненные цели",
    "仅播报已完成的目标",
),

# --- objective progress announced to the group -------------------------------
# These are the lines OTHER PLAYERS read, so they carry as few words as the
# report allows: the objective name and the counter come from the client's own
# quest log and are already in the reader's game language, but anything the
# addon adds around them is in the SENDER's addon language and cannot be
# anything else.
"ANNOUNCE_OBJECTIVE_LINE": (
    "[UQ] %s: %s/%s",
    "[UQ] %s : %s/%s",
    "[UQ] %s: %s/%s",
    "[UQ] %s：%s/%s",
),
"ANNOUNCE_OBJECTIVE_DONE": (
    "[UQ] %s: complete",
    "[UQ] %s : terminé",
    "[UQ] %s: выполнено",
    "[UQ] %s：完成",
),
"ANNOUNCE_PEER_LINE": (
    "%s: %s",
    "%s : %s",
    "%s: %s",
    "%s：%s",
),
"ANNOUNCE_BLOCKED": (
    "the client refuses to let an addon write in chat, so objective progress "
    "now goes only to group members running UnrealQuest",
    "le client interdit à un addon d'écrire dans le chat : la progression des "
    "objectifs n'ira plus qu'aux membres du groupe qui utilisent UnrealQuest",
    "клиент не позволяет "
    "аддону писать в чат, "
    "поэтому прогресс "
    "целей теперь видят "
    "только участники "
    "группы с UnrealQuest",
    "客户端不允许插件在聊天中发言，"
    "目标进度现在只会发给使用 UnrealQuest "
    "的小队成员",
),
"SETTINGS_TAB_IMPORT": (
    "Import", "Importer", "Импорт", "导入"),
"SETTINGS_HEADING_COMPLETED_QUESTS": (
    "Completed quests", "Quêtes terminées", "Выполненные задания", "已完成的任务"),
"SETTINGS_COMPLETED_DESCRIPTION": (
    u"Hides quests this character already turned in from the maps.",
    u"Retire des cartes les quetes deja rendues par ce personnage.",
    u"Убирает с карт задания, уже сданные этим персонажем.",
    u"地图不再显示该角色已交付的任务。",
),
"SETTINGS_COMPLETED_AUTO_IMPORT": (
    "Import completed quests at login", "Importer les quêtes terminées à la connexion",
    "Импортировать выполненные задания при входе", "登录时导入已完成的任务"),
"COMPLETED_BUTTON_IMPORT": (
    "Import completed quests", "Importer les quêtes terminées",
    "Импорт выполненных заданий", "导入已完成的任务"),
"COMPLETED_BUTTON_WAITING": (
    "Waiting for the server", "En attente du serveur",
    "Ожидание сервера", "正在等待服务器"),
"COMPLETED_SHORT_IDLE": (
    "Not imported yet this session.", "Pas encore importé pendant cette session.",
    "В этой сессии импорт ещё не выполнялся.", "本次会话尚未导入。"),
"COMPLETED_SHORT_WAITING": (
    "Asking the server...", "Interrogation du serveur...",
    "Запрос к серверу...", "正在查询服务器……"),
"COMPLETED_SHORT_UNSUPPORTED": (
    "This game client cannot ask the server for completed quests.",
    "Ce client de jeu ne peut pas demander les quêtes terminées au serveur.",
    "Этот игровой клиент не может запросить у сервера выполненные задания.",
    "此游戏客户端无法向服务器查询已完成的任务。",
),
"COMPLETED_SHORT_RESULT": (
    "Last import: %s new, %s already known.",
    "Dernier import : %s nouvelles, %s déjà connues.",
    "Последний импорт: новых %s, уже известных %s.",
    "上次导入：新增 %s，已知 %s。",
),
"COMPLETED_NOTHING_NEW": (
    "the server's completed quests are all already known.",
    "toutes les quêtes terminées du serveur sont déjà connues.",
    "все выполненные задания с сервера уже известны.",
    "服务器上的已完成任务均已记录。",
),
"COMPLETED_SERVER_EMPTY": (
    "The server reports no completed quests for this character.",
    "Le serveur n'indique aucune quête terminée pour ce personnage.",
    "Сервер не сообщает о выполненных заданиях этого персонажа.",
    "服务器显示该角色没有已完成的任务。",
),
"COMPLETED_NO_ANSWER": (
    "The server did not answer -- try again in a few seconds.",
    "Le serveur n'a pas répondu -- réessayez dans quelques secondes.",
    "Сервер не ответил -- попробуйте снова через несколько секунд.",
    "服务器未响应 -- 请几秒后重试。",
),
"COMPLETED_UNSUPPORTED": (
    "this game client cannot ask the server for completed quests.",
    "ce client de jeu ne peut pas demander les quêtes terminées au serveur.",
    "этот игровой клиент не может запросить у сервера выполненные задания.",
    "此游戏客户端无法向服务器查询已完成的任务。",
),
"COMPLETED_STILL_WAITING": (
    "still waiting for the server's answer.",
    "toujours en attente de la réponse du serveur.",
    "всё ещё ожидается ответ сервера.",
    "仍在等待服务器响应。",
),
"COMPLETED_REQUEST_FAILED": (
    "the completed-quest request could not be sent.",
    "la demande des quêtes terminées n'a pas pu être envoyée.",
    "не удалось отправить запрос выполненных заданий.",
    "无法发送已完成任务的查询。",
),
"COMPLETED_ASKING": (
    "asking the server for this character's completed quests...",
    "demande au serveur des quêtes terminées de ce personnage...",
    "запрос у сервера выполненных заданий этого персонажа...",
    "正在向服务器查询该角色的已完成任务……",
),
"SETTINGS_MINIMAP_TOOLTIP": (
    "Click to open the options.",
    "Cliquez pour ouvrir les options.",
    "Нажмите, чтобы открыть настройки.",
    "点击打开选项。",
),
"SETTINGS_MINIMAP_DRAG_HINT": (
    "Drag to move it around the minimap.",
    "Faites-le glisser pour le deplacer autour de la minicarte.",
    "Перетащите, чтобы передвинуть по краю миникарты.",
    "拖动可沿小地图移动。",
),
"SETTINGS_IN_UNREALUI": (
    "the UnrealQuest options are in the unrealUI settings window (/uui)",
    "les options d'UnrealQuest se trouvent dans la fenêtre de réglages d'unrealUI (/uui)",
    "настройки UnrealQuest находятся в окне настроек unrealUI (/uui)",
    "UnrealQuest 的选项位于 unrealUI 的设置窗口中（/uui）",
),
"SETTINGS_LANGUAGE": (
    "Addon language",
    "Langue de l'addon",
    "Язык аддона",
    "插件语言",
),
"SETTINGS_LANGUAGE_CHANGED": (
    "language set to %s",
    "langue réglée sur %s",
    "язык установлен на %s",
    "语言已设为 %s",
),
"SETTINGS_LANGUAGE_RELOAD": (
    "  type /reload to redraw the interface in it",
    "  tapez /reload pour redessiner l'interface dans cette langue",
    "  введите /reload, чтобы перерисовать интерфейс на этом языке",
    "  输入 /reload 以用该语言重绘界面",
),
"SETTINGS_WARN_PAGE_TOO_TALL": (
    "the options page is %spx tall but the window shows %spx; the last options are cut off",
    "la page d'options fait %s px de haut mais la fenêtre en affiche %s ; les dernières "
    "options sont coupées",
    "страница настроек высотой %s px, а окно показывает %s px; последние параметры обрезаны",
    "选项页面高 %s 像素，但窗口仅显示 %s 像素；最后几个选项被截断",
),
"SETTINGS_WARN_UNREALUI_REFUSED": (
    "unrealUI refused the UnrealQuest options page; using UnrealQuest's own window",
    "unrealUI a refusé la page d'options d'UnrealQuest ; utilisation de la fenêtre "
    "propre à UnrealQuest",
    "unrealUI отклонил страницу настроек UnrealQuest; используется собственное окно UnrealQuest",
    "unrealUI 拒绝了 UnrealQuest 的选项页面；改用 UnrealQuest 自己的窗口",
),
"SETTINGS_WARN_NO_WINDOW": (
    "the settings window could not be created; every option is still on /uq",
    "la fenêtre de réglages n'a pas pu être créée ; toutes les options restent sur /uq",
    "окно настроек не удалось создать; все параметры по-прежнему доступны через /uq",
    "无法创建设置窗口；所有选项仍可通过 /uq 使用",
),
"SETTINGS_WARN_DRAG_FAILED": (
    "the settings window refused to move (StartMoving failed)",
    "la fenêtre de réglages a refusé de bouger (échec de StartMoving)",
    "окно настроек отказалось перемещаться (StartMoving не сработал)",
    "设置窗口拒绝移动（StartMoving 失败）",
),
"SETTINGS_WARN_NO_HANDLE": (
    "the settings window has no drag handle; it cannot be moved",
    "la fenêtre de réglages n'a pas de poignée ; elle ne peut pas être déplacée",
    "у окна настроек нет области перетаскивания; его нельзя переместить",
    "设置窗口没有拖动区域；无法移动",
),
"SETTINGS_WARN_NO_POSITION": (
    "the settings window could not report its position; it will reopen where it was",
    "la fenêtre de réglages n'a pas pu indiquer sa position ; elle rouvrira au même endroit",
    "окно настроек не смогло сообщить свою позицию; оно откроется там же, где было",
    "设置窗口无法报告其位置；它将在原处重新打开",
),
})

# --- pfQuest import ----------------------------------------------------------
STRINGS.update({
"PFQUEST_BUTTON_IMPORT": (
    "Import from pfQuest", "Importer depuis pfQuest", "Импорт из pfQuest", "从 pfQuest 导入"),
"PFQUEST_BUTTON_WAITING": (
    "Waiting for /reload", "En attente de /reload", "Ожидание /reload", "等待 /reload"),
"PFQUEST_BUTTON_NOT_INSTALLED": (
    "pfQuest not installed", "pfQuest non installé", "pfQuest не установлен", "未安装 pfQuest"),
"PFQUEST_BUTTON_NO_HISTORY": (
    "pfQuest has no history", "pfQuest n'a pas d'historique",
    "У pfQuest нет истории", "pfQuest 没有历史记录"),
"PFQUEST_BUTTON_ENABLE_AND_IMPORT": (
    "Enable pfQuest and import", "Activer pfQuest et importer",
    "Включить pfQuest и импортировать", "启用 pfQuest 并导入"),

"PFQUEST_SHORT_EMPTY_HISTORY": (
    "pfQuest is loaded, but its history for this character is empty.",
    "pfQuest est chargé, mais son historique pour ce personnage est vide.",
    "pfQuest загружен, но его история для этого персонажа пуста.",
    "pfQuest 已加载，但该角色的历史记录为空。",
),
"PFQUEST_SHORT_NOTHING_NEW": (
    "pfQuest's history holds nothing this addon has not already recorded.",
    "L'historique de pfQuest ne contient rien que cet addon n'ait déjà enregistré.",
    "В истории pfQuest нет ничего, чего аддон ещё не записал.",
    "pfQuest 的历史记录中没有本插件尚未记录的内容。",
),
"PFQUEST_SHORT_PENDING": (
    "pfQuest is on for one reload -- type /reload to run the import.",
    "pfQuest est activé pour un rechargement -- tapez /reload pour lancer l'import.",
    "pfQuest включён на одну перезагрузку -- введите /reload, чтобы выполнить импорт.",
    "pfQuest 已为一次重载启用 -- 输入 /reload 以运行导入。",
),
"PFQUEST_SHORT_DISABLED": (
    "pfQuest is installed but disabled -- the button borrows it for one reload.",
    "pfQuest est installé mais désactivé -- le bouton l'emprunte pour un rechargement.",
    "pfQuest установлен, но отключён -- кнопка позаимствует его на одну перезагрузку.",
    "pfQuest 已安装但被禁用 -- 按钮会为一次重载临时借用它。",
),
"PFQUEST_SHORT_MISSING": (
    "pfQuest is not installed, so there is no saved history to import.",
    "pfQuest n'est pas installé, il n'y a donc aucun historique à importer.",
    "pfQuest не установлен, поэтому импортировать нечего.",
    "未安装 pfQuest，因此没有可导入的历史记录。",
),
"PFQUEST_SHORT_EMPTY": (
    "pfQuest is loaded but has recorded no completed quests here.",
    "pfQuest est chargé mais n'a enregistré aucune quête terminée ici.",
    "pfQuest загружен, но не записал здесь ни одного выполненного задания.",
    "pfQuest 已加载，但此处未记录任何已完成的任务。",
),
"PFQUEST_SHORT_NO_HISTORY_YET": (
    "pfQuest is enabled but has written no history for this character yet.",
    "pfQuest est activé mais n'a pas encore écrit d'historique pour ce personnage.",
    "pfQuest включён, но ещё не записал историю для этого персонажа.",
    "pfQuest 已启用，但尚未为该角色写入历史记录。",
),

"PFQUEST_LONG_PENDING": (
    "pfQuest has been switched on for one reload. Type /reload and the import runs "
    "by itself, then switches it off again.",
    "pfQuest a été activé pour un rechargement. Tapez /reload : l'import se lance "
    "tout seul, puis le désactive à nouveau.",
    "pfQuest включён на одну перезагрузку. Введите /reload -- импорт выполнится сам, "
    "после чего pfQuest снова выключится.",
    "pfQuest 已为一次重载启用。输入 /reload，导入会自动运行，随后再次将其关闭。",
),
"PFQUEST_LONG_DISABLED": (
    "pfQuest is installed but disabled, so its saved history is not in memory. The "
    "button switches it on for one reload, imports, and switches it back off.",
    "pfQuest est installé mais désactivé, son historique n'est donc pas en mémoire. "
    "Le bouton l'active pour un rechargement, importe, puis le désactive.",
    "pfQuest установлен, но отключён, поэтому его история не в памяти. Кнопка включит "
    "его на одну перезагрузку, выполнит импорт и снова выключит.",
    "pfQuest 已安装但被禁用，因此其保存的历史不在内存中。按钮会为一次重载启用它，"
    "完成导入后再将其关闭。",
),
"PFQUEST_LONG_MISSING": (
    "pfQuest is not installed, so there is no saved history to import from.",
    "pfQuest n'est pas installé, il n'y a donc aucun historique à importer.",
    "pfQuest не установлен, поэтому импортировать историю неоткуда.",
    "未安装 pfQuest，因此没有可供导入的历史记录。",
),
"PFQUEST_LONG_EMPTY": (
    "pfQuest is loaded but has recorded no completed quests for this character, so "
    "there is nothing to import.",
    "pfQuest est chargé mais n'a enregistré aucune quête terminée pour ce personnage, "
    "il n'y a donc rien à importer.",
    "pfQuest загружен, но не записал для этого персонажа ни одного выполненного "
    "задания, поэтому импортировать нечего.",
    "pfQuest 已加载，但未记录该角色任何已完成的任务，因此没有可导入的内容。",
),
"PFQUEST_LONG_NOT_RUN_YET": (
    "pfQuest is enabled but its files have not run yet -- type /reload.",
    "pfQuest est activé mais ses fichiers n'ont pas encore été exécutés -- tapez /reload.",
    "pfQuest включён, но его файлы ещё не выполнены -- введите /reload.",
    "pfQuest 已启用，但其文件尚未运行 -- 请输入 /reload。",
),
"PFQUEST_LONG_COUNTS": (
    "%s completed in pfQuest's history: %s to import, %s already here.",
    "%s terminées dans l'historique de pfQuest : %s à importer, %s déjà présentes.",
    "%s выполнено в истории pfQuest: %s к импорту, %s уже здесь.",
    "pfQuest 历史中有 %s 个已完成：%s 个待导入，%s 个已存在。",
),
"PFQUEST_LONG_WAITING": (
    "%s waiting on the title index.",
    "%s en attente de l'index des titres.",
    "%s ожидают индекс названий.",
    "%s 个正在等待标题索引。",
),
"PFQUEST_LONG_SKIPPED": (
    "%s skipped (not in this client's quest data, or an ambiguous title).",
    "%s ignorées (absentes des données de quête de ce client, ou titre ambigu).",
    "%s пропущено (нет в данных заданий этого клиента либо неоднозначное название).",
    "%s 个已跳过（不在此客户端的任务数据中，或标题不明确）。",
),
"PFQUEST_LONG_PREVIOUS": (
    "%s imported previously.",
    "%s importées précédemment.",
    "%s импортировано ранее.",
    "%s 个先前已导入。",
),

"PFQUEST_PRESS_MISSING": (
    "pfQuest is not installed, so there is no saved history to import",
    "pfQuest n'est pas installé, il n'y a donc aucun historique à importer",
    "pfQuest не установлен, поэтому импортировать нечего",
    "未安装 pfQuest，因此没有可导入的历史记录",
),
"PFQUEST_PRESS_EMPTY": (
    "pfQuest is loaded but has recorded no completed quests for this character, so "
    "there is nothing to import",
    "pfQuest est chargé mais n'a enregistré aucune quête terminée pour ce personnage, "
    "il n'y a donc rien à importer",
    "pfQuest загружен, но не записал для этого персонажа ни одного выполненного "
    "задания, поэтому импортировать нечего",
    "pfQuest 已加载，但未记录该角色任何已完成的任务，因此没有可导入的内容",
),
"PFQUEST_PRESS_ALREADY_PENDING": (
    "pfQuest is already switched on for the import -- type /reload to run it",
    "pfQuest est déjà activé pour l'import -- tapez /reload pour le lancer",
    "pfQuest уже включён для импорта -- введите /reload, чтобы выполнить его",
    "pfQuest 已为导入启用 -- 输入 /reload 以运行",
),
"PFQUEST_NOTHING_NEW": (
    "nothing new to import: %s",
    "rien de nouveau à importer : %s",
    "нет ничего нового для импорта: %s",
    "没有新内容可导入：%s",
),
"PFQUEST_ENABLE_REFUSED": (
    "the client would not change pfQuest's enabled state; enable pfQuest in the addon "
    "list yourself and press this again",
    "le client a refusé de changer l'état d'activation de pfQuest ; activez pfQuest "
    "vous-même dans la liste des addons puis réessayez",
    "клиент не изменил состояние pfQuest; включите pfQuest в списке аддонов вручную "
    "и нажмите ещё раз",
    "客户端未能更改 pfQuest 的启用状态；请自行在插件列表中启用 pfQuest 后再试一次",
),
"PFQUEST_ENABLED_FOR_RELOAD": (
    "pfQuest has been switched on for one reload",
    "pfQuest a été activé pour un rechargement",
    "pfQuest включён на одну перезагрузку",
    "pfQuest 已为一次重载启用",
),
"PFQUEST_ENABLED_FOR_RELOAD_HINT": (
    "type /reload -- the import runs by itself, then switches pfQuest back off",
    "tapez /reload -- l'import se lance tout seul, puis désactive à nouveau pfQuest",
    "введите /reload -- импорт выполнится сам, затем pfQuest снова выключится",
    "输入 /reload -- 导入会自动运行，随后再次关闭 pfQuest",
),
"PFQUEST_RESUME_NOTHING_NEW": (
    "pfQuest's history had nothing new to import",
    "l'historique de pfQuest n'avait rien de nouveau à importer",
    "в истории pfQuest не нашлось ничего нового для импорта",
    "pfQuest 的历史记录中没有新内容可导入",
),
"PFQUEST_RESTORED_OFF": (
    "pfQuest has been switched back off, as it was before",
    "pfQuest a été désactivé, comme avant",
    "pfQuest снова выключен, как и было раньше",
    "pfQuest 已恢复为关闭状态",
),
"PFQUEST_RESUME_TIMED_OUT": (
    "pfQuest was switched on for the import but its history never appeared; nothing "
    "was imported and pfQuest has been put back as it was",
    "pfQuest a été activé pour l'import mais son historique n'est jamais apparu ; "
    "rien n'a été importé et pfQuest a été remis comme avant",
    "pfQuest был включён для импорта, но его история так и не появилась; ничего не "
    "импортировано, pfQuest возвращён в прежнее состояние",
    "已为导入启用 pfQuest，但其历史记录始终未出现；未导入任何内容，"
    "pfQuest 已恢复原状",
),

# --- rare / elite proximity alert --------------------------------------------
# The four creature ranks the bundled world data carries in units[id].rnk.
"RARE_RANK_ELITE": (u"Elite", u"Élite", u"Элитный", u"精英"),
"RARE_RANK_RARE_ELITE": (
    u"Rare Elite",
    u"Élite rare",
    u"Редкий элитный",
    u"稀有精英",
),
"RARE_RANK_BOSS": (
    u"Boss",
    u"Boss",
    u"Босс",
    u"首领",
),
"RARE_RANK_RARE": (
    u"Rare",
    u"Rare",
    u"Редкий",
    u"稀有",
),

# The line the card opens on. One per rank, not one pattern with the rank
# poured into it: French alone needs "un rare" against "une elite rare".
"RARE_NEARBY_RARE": (
    u"A rare creature is nearby",
    u"Une créature rare est à proximité",
    u"Рядом редкое существо",
    u"附近有稀有怪",
),
"RARE_NEARBY_RARE_ELITE": (
    u"A rare elite is nearby",
    u"Une élite rare est à proximité",
    u"Рядом редкий элитный",
    u"附近有稀有精英",
),
"RARE_NEARBY_BOSS": (
    u"A boss is nearby",
    u"Un boss est à proximité",
    u"Рядом босс",
    u"附近有首领",
),
"RARE_NEARBY_ELITE": (
    u"An elite is nearby",
    u"Une élite est à proximité",
    u"Рядом элитный",
    u"附近有精英",
),
"RARE_ALERT_SUBTITLE_LEVEL": (
    u"%s — level %s",
    u"%s — niveau %s",
    u"%s — уровень %s",
    u"%s — %s 级",
),
"RARE_ALERT_CHAT": (
    u"%s (%s) is within %s yards of a recorded spawn",
    u"%s (%s) est à %s mètres d'une apparition connue",
    u"%s (%s) — в %s м от известной точки появления",
    u"%s（%s）距已知刷新点 %s 码",
),
"RARE_ALERT_KILLED": (
    u"Killed: %s",
    u"Tue : %s",
    u"Убито: %s",
    u"击杀：%s",
),

# --- settings page: the rare alert rows --------------------------------------
# One switch per rank the proximity alert can raise, and they share the width
# of a single option row -- so each label is ONE word in every language, and a
# plural noun rather than a sentence: the row sits directly under the alert
# distance slider and is read as a list of what that alert covers.
"SETTINGS_RARE_ALERT_RARES": (
    u"Rares",
    u"Rares",
    u"Редкие",
    u"稀有",
),
# The rank-2 rare elites, not the 816 ordinary elites: those are never alerted
# about (Database:IsAlertWorthy) and have no switch here.
"SETTINGS_RARE_ALERT_ELITES": (
    u"Elites",
    u"Elites",
    u"Элитные",
    u"精英",
),
"SETTINGS_RARE_ALERT_BOSSES": (
    u"Bosses",
    u"Boss",
    u"Боссы",
    u"首领",
),
"SETTINGS_RARE_ALERT_RANGE": (
    u"Alert distance (yards)",
    u"Distance d'alerte (metres)",
    u"Дистанция оповещения (м)",
    u"提醒距离（码）",
),
"SETTINGS_QUESTLOG_REWARDS": (
    "Experience and reputation rewards",
    "Recompenses en experience et reputation",
    "Награды опытом и репутацией",
    "经验和声望奖励",
),
"SETTINGS_REWARD_QUALITY_COLORS": (
    "Reward names in quality colours",
    "Noms des recompenses en couleurs de qualite",
    "Цвет качества у названий наград",
    "奖励名称按品质着色",
),
"SETTINGS_REWARD_GEAR_ADVISOR": (
    "Quest reward advisor",
    "Conseiller de recompenses",
    "Советник по наградам",
    "任务奖励建议",
),
"SETTINGS_TARGET_QUEST_ICON": (
    u"Quest icon on the target portrait",
    u"Icone de quete sur le portrait de la cible",
    u"Значок задания на портрете цели",
    u"目标头像上的任务图标",
),
"SETTINGS_NAMEPLATE_QUEST_ICON": (
    u"Quest number on nameplates",
    u"Numero de quete sur les barres de nom",
    u"Номер задания на полосах имени",
    u"姓名板上的任务编号",
),
"SETTINGS_MINIMAP_FOLLOW_ARROW": (
    u"Minimap arrow to followed quest",
    u"Fleche mini-carte vers la quete suivie",
    u"Стрелка к заданию на миникарте",
    u"小地图上指向追踪任务的箭头",
),
"SETTINGS_QUEST_ROUTE": (
    u"Route to the followed quest",
    u"Trajet vers la quete suivie",
    u"Путь к отслеживаемому заданию",
    u"前往追踪任务的路线",
),
"SETTINGS_TOOLTIP_RESPAWN": (
    u"Respawn timers in tooltips",
    u"Temps de reapparition dans les infobulles",
    u"Таймеры возрождения в подсказках",
    u"鼠标提示中的刷新时间",
),
"TOOLTIP_RESPAWN": (
    u"Respawn: %s",
    u"Reapparition : %s",
    u"Возрождение: %s",
    u"刷新时间：%s",
),
})
