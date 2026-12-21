-- DSH.app: запускает DeepSeek Harness (dsh web) и открывает его отдельным окном.
-- Закрыл окно — сервер останавливается и приложение выходит. Выход из Dock — то же.

property helper : ""
property sawWindow : false

on run
	set helper to quoted form of (POSIX path of (path to me) & "Contents/Resources/dsh-launcher.sh")
	set sawWindow to false
	if not ensureDsh() then
		quit
		return
	end if
	try
		set out to do shell script helper & " start"
	on error errMsg
		display alert "DSH не запустился" message errMsg as critical
		quit
		return
	end try
	if out starts with "ERR" then
		display alert "DSH не запустился" message out as critical
		quit
		return
	end if
	do shell script helper & " window"
end run

on splitWords(s)
	set AppleScript's text item delimiters to " "
	set parts to text items of s
	set AppleScript's text item delimiters to ""
	return parts
end splitWords

on ensureDsh()
	set parts to splitWords(do shell script helper & " check")
	set checkState to item 1 of parts
	if checkState is "offline" then
		display alert "DSH не установлен" message "Нет связи с реестром npm — скачать DSH сейчас не получится. Проверь сеть и запусти приложение снова." as critical
		return false
	else if checkState is "missing" then
		set ver to item 2 of parts
		try
			display dialog "DSH ещё не установлен. Скачать версию " & ver & "?" & return & return & "Это займёт несколько минут." buttons {"Отмена", "Установить"} default button "Установить" cancel button "Отмена" with title "DSH" with icon note
		on error
			return false
		end try
		return runInstall(ver, false)
	else if checkState is "update" then
		set cur to item 2 of parts
		set ver to item 3 of parts
		set answer to display dialog "Вышла новая версия DSH: " & ver & return & "Сейчас установлена: " & cur & return & return & "Обновление займёт несколько минут." buttons {"Позже", "Обновить"} default button "Обновить" with title "DSH" with icon note
		if button returned of answer is "Обновить" then return runInstall(ver, true)
	end if
	return true
end ensureDsh

on runInstall(ver, hasOld)
	set stat to do shell script helper & " install " & quoted form of ver
	if stat starts with "ERR" then
		display alert "Не удалось начать установку" message stat as critical
		return hasOld
	end if
	set progress total steps to -1
	set progress completed steps to 0
	set progress description to "Установка DSH " & ver
	set progress additional description to "Подготовка…"
	set t0 to current date
	try
		repeat
			delay 1
			set stat to do shell script helper & " install-status"
			if stat starts with "done" then exit repeat
			if stat starts with "fail" then error stat number 9001
			set secs to (current date) - t0
			set mm to secs div 60
			set ss to text -2 thru -1 of ("0" & (secs mod 60))
			set progress additional description to "Загружено пакетов: " & (text 5 thru -1 of stat) & "   ·   " & mm & ":" & ss
		end repeat
	on error errMsg number errNum
		set progress total steps to 0
		set progress description to ""
		set progress additional description to ""
		if errNum is -128 then
			do shell script helper & " install-cancel"
			return hasOld
		end if
		set details to errMsg
		if details starts with "fail" then set details to text 5 thru -1 of details
		set details to details & return & return & "Лог: ~/Library/Logs/DSH-Launcher/install.log"
		if hasOld then
			display alert "Обновление не удалось" message details & return & return & "Запускаю прежнюю версию." as warning
			return true
		end if
		display alert "Установка не удалась" message details as critical
		return false
	end try
	set progress total steps to 0
	set progress description to ""
	set progress additional description to ""
	return true
end runInstall

on reopen
	-- Клик по иконке, когда приложение уже запущено: открыть окно снова, если его закрыли.
	if helper is not "" then
		if (do shell script helper & " alive") is "no" then do shell script helper & " window"
	end if
end reopen

on idle
	if helper is "" then return 3
	set alive to do shell script helper & " alive"
	if alive is "yes" then
		set sawWindow to true
	else if sawWindow then
		-- Окно было и закрылось — выходим (сервер гасится в on quit).
		quit
	end if
	return 3
end idle

on quit
	if helper is not "" then
		try
			do shell script helper & " stop"
		end try
	end if
	continue quit
end quit
