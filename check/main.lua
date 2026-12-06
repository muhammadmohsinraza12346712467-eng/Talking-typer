require "import"
import "android.widget.*"
import "android.view.*"
import "android.app.*"
import "android.content.*"
import "android.hardware.*"
import "android.media.*"
import "android.os.*"
import "android.graphics.*"
import "android.speech.tts.*"
import "android.text.TextWatcher"
import "android.view.inputmethod.InputMethodManager"
import "java.io.File"

-- ==================== [GLOBAL - SAME AS BEFORE] ====================
_G.prefs = service.getSharedPreferences("TALKING_TYPER_PREFS_V2", 0)
local mainHandler = Handler(Looper.getMainLooper())
_G.currentUiState = "NONE" 
local globalDialog = nil

local currentLessonIndex = 1
local currentTaskIndex = 1
local taskRepeatCount = 0
local lessonTimer = nil
local currentTaskList = {}
local lessonStartTime = 0
local totalCorrectChars = 0
local totalWrongChars = 0
local prevInputLen = 0
local lastAnnouncedWrong = ""
local isAutoDeleting = false
local gameScore = 0
local gameRound = 0
local gameTarget = ""
local gameTimer = nil
local gameTimeLeft = 30
local lessonTimeMinutes = _G.prefs.getInt("lesson_time_min", 5)

-- ==================== [PROFILE + DIAMONDS] ====================
local profileFolder = "/storage/emulated/0/Tool/Talking Typer/"
local profileFilePath = profileFolder .. "profile.txt"
local scoresFilePath = profileFolder .. "scores.txt"
_G.userProfile = { name = "Student", lessonsCompleted = 0, bestWpm = 0, bestAccuracy = 0, totalPractice = 0, diamonds = 0 }

local function ensureFolder()
  pcall(function() local f = File(profileFolder) if not f.exists() then f.mkdirs() end end)
end
local function saveProfile()
  ensureFolder()
  pcall(function()
    local f = io.open(profileFilePath, "w")
    if f ~= nil then
      f:write(_G.userProfile.name .. "\n") f:write(tostring(_G.userProfile.lessonsCompleted) .. "\n")
      f:write(tostring(_G.userProfile.bestWpm) .. "\n") f:write(tostring(_G.userProfile.bestAccuracy) .. "\n") f:write(tostring(_G.userProfile.totalPractice) .. "\n") f:write(tostring(_G.userProfile.diamonds) .. "\n") f:close()
    end
  end)
end
local function loadProfile()
  ensureFolder()
  local exists = false
  pcall(function() local f = File(profileFilePath) if f.exists() then exists = true end end)
  if not exists then return false end
  pcall(function()
    local f = io.open(profileFilePath, "r")
    if f ~= nil then
      local name = f:read("*l") local lc = f:read("*l") local bw = f:read("*l") local ba = f:read("*l") local tp = f:read("*l") local dm = f:read("*l") f:close()
      if name ~= nil and name ~= "" then _G.userProfile.name = name end
      if lc ~= nil then _G.userProfile.lessonsCompleted = tonumber(lc) or 0 end
      if bw ~= nil then _G.userProfile.bestWpm = tonumber(bw) or 0 end
      if ba ~= nil then _G.userProfile.bestAccuracy = tonumber(ba) or 0 end
      if tp ~= nil then _G.userProfile.totalPractice = tonumber(tp) or 0 end
      if dm ~= nil then _G.userProfile.diamonds = tonumber(dm) or 0 end
    end
  end)
  return true
end
local function diamondsForAccuracy(acc)
  if acc >= 90 then return 10
  elseif acc >= 80 then return 9
  elseif acc >= 70 then return 8
  elseif acc >= 60 then return 7
  else return 5 end
end
local function saveScore(lessonTitle, wpm, accuracy)
  ensureFolder()
  pcall(function()
    local f = io.open(scoresFilePath, "a")
    if f ~= nil then local dateStr = os.date("%Y-%m-%d %H:%M") f:write(dateStr .. " | " .. lessonTitle .. " | " .. tostring(wpm) .. " WPM | " .. tostring(accuracy) .. "%\n") f:close() end
  end)
  _G.userProfile.lessonsCompleted = _G.userProfile.lessonsCompleted + 1
  _G.userProfile.totalPractice = _G.userProfile.totalPractice + 1
  if wpm > _G.userProfile.bestWpm then _G.userProfile.bestWpm = wpm end
  if accuracy > _G.userProfile.bestAccuracy then _G.userProfile.bestAccuracy = accuracy end
  local earned = diamondsForAccuracy(accuracy)
  _G.userProfile.diamonds = _G.userProfile.diamonds + earned
  saveProfile()
  return earned
end
local function saveGameScore(gameTitle, points)
  ensureFolder()
  pcall(function()
    local f = io.open(scoresFilePath, "a")
    if f ~= nil then local dateStr = os.date("%Y-%m-%d %H:%M") f:write(dateStr .. " | GAME: " .. gameTitle .. " | Points: " .. tostring(points) .. "\n") f:close() end
  end)
  _G.userProfile.totalPractice = _G.userProfile.totalPractice + 1
  saveProfile()
end
local function loadScores()
  local lines = {}
  pcall(function() local f = io.open(scoresFilePath, "r") if f ~= nil then for line in f:lines() do table.insert(lines, line) end f:close() end end)
  return lines
end
local function resetProfileData()
  pcall(function() local sf = File(scoresFilePath) if sf.exists() then sf.delete() end end)
  _G.userProfile.lessonsCompleted = 0 _G.userProfile.bestWpm = 0 _G.userProfile.bestAccuracy = 0 _G.userProfile.totalPractice = 0 _G.userProfile.diamonds = 0
  saveProfile()
end

local keyGuide = {
  a = "left pinky finger, home row, first key from left", s = "left ring finger, home row, second key from left",
  d = "left middle finger, home row, third key from left", f = "left index finger, home row, fourth key from left",
  g = "left index finger, home row, fifth key from left", h = "right index finger, home row, sixth key from left",
  j = "right index finger, home row, seventh key from left", k = "right middle finger, home row, eighth key from left",
  l = "right ring finger, home row, ninth key from left", q = "left pinky finger, top row, first key from left",
  w = "left ring finger, top row, second key from left", e = "left middle finger, top row, third key from left",
  r = "left index finger, top row, fourth key from left", t = "left index finger, top row, fifth key from left",
  y = "right index finger, top row, sixth key from left", u = "right index finger, top row, seventh key from left",
  i = "right middle finger, top row, eighth key from left", o = "right ring finger, top row, ninth key from left",
  p = "right pinky finger, top row, last key from left", z = "left pinky finger, bottom row, first key from left",
  x = "left ring finger, bottom row, second key from left", c = "left middle finger, bottom row, third key from left",
  v = "left index finger, bottom row, fourth key from left", b = "left index finger, bottom row, fifth key from left",
  n = "right index finger, bottom row, sixth key from left", m = "right index finger, bottom row, seventh key from left",
  [" "] = "both thumbs, space bar, bottom long key in center",
}
local function getKeyPosition(ch) local pos = keyGuide[ch] if pos ~= nil then return pos end return "on your Android keyboard" end

local lessonsData = {
  [1] = { title = "1. Home Row - Left Hand", spell = true, instruction = "Welcome to lesson 1. Keep your left hand on home row. Your pinky on a, ring finger on s, middle finger on d, index finger on f. Do not look at keyboard. Listen and type slowly.", tasks = { "as", "ad", "af", "sa", "da", "fa", "asdf", "fada", "sasa", "dada" } },
  [2] = { title = "2. Home Row - Right Hand", spell = true, instruction = "Welcome to lesson 2. Now right hand. Index finger on j, middle finger on k, ring finger on l, pinky on h. Keep both thumbs on space bar. Type slowly and correctly.", tasks = { "jk", "jl", "jh", "kj", "lj", "hj", "jkl", "hjkl", "jaja", "kaka" } },
  [3] = { title = "3. Home Row - Both Hands", spell = false, instruction = "Welcome to lesson 3. Now both hands together on home row. I will say a word, you type it. If you type wrong letter, I will tell you the correct letter and its position. Do not rush.", tasks = { "ask", "sad", "dad", "lad", "fall", "half", "glass", "salad", "flash", "has" } },
  [4] = { title = "4. Top Row Practice", spell = true, instruction = "Welcome to lesson 4. Top row is just above home row. Move your finger up one row, type, and come back to home row. Never move your whole hand.", tasks = { "aq", "sw", "de", "fr", "gt", "hy", "ju", "ki", "lo", "op" } },
  [5] = { title = "5. Top Row Words", spell = false, instruction = "Welcome to lesson 5. Now we will type real words using top row. Listen to the full word, imagine its letters, then type. Speed will come later, accuracy first.", tasks = { "read", "tree", "wire", "hope", "fire", "quite", "type", "power", "water", "route" } },
  [6] = { title = "6. Bottom Row Practice", spell = true, instruction = "Welcome to lesson 6. Bottom row is just below home row. Move your finger down one row, type, and come back. Keep your wrists still.", tasks = { "zx", "zc", "xv", "cv", "vb", "bn", "nm", "zxcv", "cvbn", "zxcvbnm" } },
  [7] = { title = "7. Bottom Row Words", spell = false, instruction = "Welcome to lesson 7. Bottom row words. If you make a mistake, I will tell you the correct letter and finger. Do not delete, just listen and type again.", tasks = { "box", "cap", "map", "van", "jam", "mix", "zip", "come", "moon", "bomb" } },
  [8] = { title = "8. Common Words - Speed Start", spell = false, instruction = "Welcome to lesson 8. Now speed starts. These are very common words. Try to type without stopping. If you are wrong, I will correct you quickly.", tasks = { "the", "and", "for", "you", "are", "but", "not", "all", "can", "had" } },
  [9] = { title = "9. Daily Life Words - Speed", spell = false, instruction = "Welcome to lesson 9. Daily life words. Keep your fingers on home row. Type smoothly, like you are speaking. No hurry, but no long stop.", tasks = { "school", "friend", "mother", "father", "book", "table", "house", "food", "water", "family" } },
  [10] = { title = "10. Longer Words - Faster", spell = false, instruction = "Welcome to lesson 10. Longer words. Break the word in your mind, then type it in one flow. Your speed is improving every day.", tasks = { "computer", "keyboard", "practice", "typing", "lesson", "listen", "speak", "learn", "write", "student" } },
  [11] = { title = "11. Sentences - Speed Practice", spell = false, instruction = "Welcome to lesson 11. Sentences. After each word, press space with your thumb. Do not stop between words. Keep flowing.", tasks = { "i can type", "this is easy", "i love typing", "practice makes perfect", "my typing is improving", "i am learning fast", "talking typer is good", "i can type fast now" } },
  [12] = { title = "12. Final Speed Test - No Stop", spell = false, instruction = "Welcome to final lesson. This is your speed test. Type continuously, no stop. I am your teacher, I am with you. If you are wrong, I will guide you. Now show your best speed.", tasks = { "typing is fun and easy", "i can type fast without stopping", "practice daily and your speed will increase", "my fingers are moving faster now", "i love to type with talking typer", "keep typing and never stop learning" } },
}
local gamesData = {
  [1] = { title = "Game 1: Find The Letter" },
  [2] = { title = "Game 2: Tap The Sound" },
  [3] = { title = "Game 3: Word Catch" },
  [4] = { title = "Game 4: Speed Tap 30 Seconds" },
  [5] = { title = "Game 5: Daily Challenge" },
}
local audioFolderPath = "/storage/emulated/0/解说/Tools/Talking typer/Audios/"

local openSettings = nil
local openAboutApp = nil
local openLessonList = nil
local openGamesList = nil
local openGamesWithWarning = nil
local openTtsEngineSelector = nil
local startTypingLesson = nil
local showLessonCompletedDialog = nil
local shareViaWhatsApp = nil
local showLessonInstruction = nil
local showProfileDialog = nil
local showDailyProgressDialog = nil
local showCreateProfile = nil
local startGame = nil

local function formatForSpelling(text)
  local result = ""
  for i = 1, #text do local ch = text:sub(i, i) if ch == " " then result = result .. "space, " else result = result .. ch .. ", " end end
  return result:match("^%s*(.-)%s*,%s*$")
end
local function getSpeakText(lesson, task) if lesson ~= nil and lesson.spell == true then return formatForSpelling(task) else return task end end

local ttsEngine = nil
local isTtsReady = false
local pendingSpeech = nil
local function applyTtsSettings()
  pcall(function()
    if ttsEngine ~= nil and isTtsReady then
      local rate = _G.prefs.getFloat("tts_speed", 1.0)
      local pitch = _G.prefs.getFloat("tts_pitch", 1.0)
      ttsEngine.setSpeechRate(rate)
      ttsEngine.setPitch(pitch)
    end
  end)
end
local function bgSpeak(text)
  mainHandler.post(Runnable({ run = function()
    if ttsEngine ~= nil and isTtsReady then pcall(function() applyTtsSettings() ttsEngine.speak(text, TextToSpeech.QUEUE_FLUSH, nil, "TalkingTyperTTS") end)
    else pendingSpeech = text pcall(function() service.speak(text, 1) end) end
  end }))
end
local function playCustomAudio(fileName, fallbackText)
  local filePath = audioFolderPath .. fileName
  local audioFile = File(filePath)
  if audioFile.exists() then
    pcall(function() local mp = MediaPlayer() mp.setDataSource(filePath) mp.prepare() mp.start() mp.setOnCompletionListener(MediaPlayer.OnCompletionListener({ onCompletion = function(mediaPlayer) mediaPlayer.release() end })) end)
  else if fallbackText then bgSpeak(fallbackText) end end
end
local function initTts(onReadyCallback)
  local selectedEngine = _G.prefs.getString("selected_tts_engine", "")
  pcall(function()
    local listener = TextToSpeech.OnInitListener({ onInit = function(status) if status == TextToSpeech.SUCCESS then isTtsReady = true applyTtsSettings() if pendingSpeech ~= nil then bgSpeak(pendingSpeech) pendingSpeech = nil end if onReadyCallback then onReadyCallback() end end end })
    if selectedEngine ~= "" then ttsEngine = TextToSpeech(service, listener, selectedEngine) else ttsEngine = TextToSpeech(service, listener) end
  end)
end

shareViaWhatsApp = function()
  pcall(function() local intent = Intent(Intent.ACTION_SEND) intent.setType("text/plain") intent.putExtra(Intent.EXTRA_TEXT, "Check out Talking Typer - An accessible typing tutor app!") intent.setPackage("com.whatsapp") intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) service.startActivity(intent) end)
end

local function clearUiState() if globalDialog ~= nil then pcall(function() globalDialog.dismiss() end) globalDialog = nil end _G.currentUiState = "NONE" end
local function createManagedDialog(stateName)
  if _G.currentUiState == stateName and globalDialog ~= nil then return nil end
  clearUiState() _G.currentUiState = stateName globalDialog = LuaDialog(service) globalDialog.setCancelable(true) return globalDialog
end
local function applyOverlayFlags(dlg)
  local window = dlg.getWindow() window.setType(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY)
  window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or 0x00080000)
  window.addFlags(WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD or 0x00400000)
  window.addFlags(WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or 0x00200000)
end

showCreateProfile = function()
  local dlg = createManagedDialog("CREATE_PROFILE") if dlg == nil then return end
  dlg.setTitle("Create Your Profile")
  local lay = LinearLayout(service).setOrientation(1).setPadding(30, 30, 30, 30)
  local txt = TextView(service).setText("Welcome to Talking Typer! Please type your name to create your profile. Your progress will be saved in your device.").setTextSize(16).setPadding(0, 0, 0, 20)
  local editName = EditText(service).setHint("Type your name here...")
  lay.addView(txt) lay.addView(editName)
  local btnSave = Button(service).setText("Save Profile").setBackgroundColor(0xFF4CAF50).setTextColor(0xFFFFFFFF)
  btnSave.setOnClickListener(function()
    local nm = tostring(editName.getText()):match("^%s*(.-)%s*$") if nm == "" then nm = "Student" end
    _G.userProfile.name = nm _G.userProfile.lessonsCompleted = 0 _G.userProfile.bestWpm = 0 _G.userProfile.bestAccuracy = 0 _G.userProfile.totalPractice = 0 _G.userProfile.diamonds = 0
    saveProfile() bgSpeak("Welcome " .. nm .. ". Your profile is created and saved.") clearUiState() _G.showMainUI()
  end)
  lay.addView(btnSave) dlg.setView(lay) applyOverlayFlags(dlg) dlg.show()
  bgSpeak("Welcome to Talking Typer. Please type your name to create your profile.")
end

showProfileDialog = function()
  local dlg = createManagedDialog("PROFILE") if dlg == nil then return end
  dlg.setTitle("My Profile")
  local layout = LinearLayout(service).setOrientation(LinearLayout.VERTICAL).setPadding(40,40,40,40)
  local function addFakeHeading(txt)
    local tv = TextView(service).setText(txt).setTextSize(20).setPadding(0,15,0,5).setFocusable(true)
    tv.getPaint().setFakeBoldText(true)
    layout.addView(tv)
  end
  local function addNormalText(txt)
    local tv = TextView(service).setText(txt).setTextSize(16).setPadding(0,0,0,15).setFocusable(true)
    layout.addView(tv)
  end
  addFakeHeading("NAME")
  addNormalText(_G.userProfile.name)
  addFakeHeading("PROGRESS")
  addNormalText("You have completed " .. tostring(_G.userProfile.lessonsCompleted) .. " lessons out of 12 lessons.")
  addFakeHeading("BEST SPEED")
  addNormalText("Your best speed is " .. tostring(_G.userProfile.bestWpm) .. " words per minute.")
  addFakeHeading("BEST ACCURACY")
  addNormalText("Your best accuracy is " .. tostring(_G.userProfile.bestAccuracy) .. " percent.")
  addFakeHeading("TOTAL PRACTICE")
  addNormalText("You have practiced " .. tostring(_G.userProfile.totalPractice) .. " times in total.")
  addFakeHeading("DIAMONDS")
  addNormalText("You have " .. tostring(_G.userProfile.diamonds) .. " diamonds. Complete a lesson to earn more diamonds. One game costs 10 diamonds.")
  addFakeHeading("PREVIOUS SCORES")
  local scores = loadScores()
  if #scores == 0 then
    addNormalText("No scores yet. Complete a lesson or game to see your progress here.")
  else
    for i = 1, #scores do
      addFakeHeading("SCORE " .. tostring(i))
      addNormalText(scores[i])
    end
  end
  local sv = ScrollView(service).addView(layout)
  local btnReset = Button(service).setText("Reset Profile").setBackgroundColor(0xFFFF9800).setTextColor(0xFFFFFFFF)
  btnReset.setOnClickListener(function()
    clearUiState()
    local cDlg = createManagedDialog("RESET_CONFIRM") if cDlg == nil then return end
    cDlg.setTitle("Reset Profile?")
    local cLay = LinearLayout(service).setOrientation(1).setPadding(30, 30, 30, 30)
    local cTxt = TextView(service).setText("Are you sure? Your scores, accuracy, speed and diamonds will be deleted. Your name " .. _G.userProfile.name .. " will remain. Profile will become empty.").setTextSize(16).setPadding(0, 0, 0, 20) cLay.addView(cTxt)
    local btnYes = Button(service).setText("Yes, Reset").setBackgroundColor(0xFFF44336).setTextColor(0xFFFFFFFF)
    btnYes.setOnClickListener(function() resetProfileData() bgSpeak("Profile reset. Your name " .. _G.userProfile.name .. " remains. Your profile is now empty.") clearUiState() showProfileDialog() end) cLay.addView(btnYes)
    local btnNo = Button(service).setText("Cancel") btnNo.setOnClickListener(function() clearUiState() showProfileDialog() end) cLay.addView(btnNo)
    cDlg.setView(cLay) applyOverlayFlags(cDlg) cDlg.show()
    bgSpeak("Are you sure you want to reset? Your scores will be deleted, but your name will remain.")
  end)
  layout.addView(btnReset)
  local btnBack = Button(service).setText("Back to Home") btnBack.setOnClickListener(function() clearUiState() _G.showMainUI() end) layout.addView(btnBack)
  dlg.setView(sv) applyOverlayFlags(dlg) dlg.show()
  bgSpeak("Profile. Swipe to read paragraph by paragraph. First paragraph, Name " .. _G.userProfile.name .. ". You have " .. tostring(_G.userProfile.diamonds) .. " diamonds.")
end

showDailyProgressDialog = function()
  local todayDate = os.date("%Y-%m-%d")
  local allScores = loadScores()
  local todayScores = {}
  for _, line in ipairs(allScores) do if string.sub(line, 1, 10) == todayDate then table.insert(todayScores, line) end end
  local todayBestWpm = 0 local todayBestAcc = 0 local todayGames = 0 local todayLessons = 0
  for _, line in ipairs(todayScores) do
    if string.find(line, "GAME:") then todayGames = todayGames + 1 else todayLessons = todayLessons + 1 local wpm = string.match(line, "(%d+)%s*WPM") local acc = string.match(line, "(%d+)%%") if wpm ~= nil then local w = tonumber(wpm) or 0 if w > todayBestWpm then todayBestWpm = w end end if acc ~= nil then local a = tonumber(acc) or 0 if a > todayBestAcc then todayBestAcc = a end end end
  end
  local dlg = createManagedDialog("DAILY_PROGRESS") if dlg == nil then return end
  dlg.setTitle("Check Daily Progress - Today")
  local layout = LinearLayout(service).setOrientation(LinearLayout.VERTICAL).setPadding(40,40,40,40)
  local function addFakeHeading(txt) local tv = TextView(service).setText(txt).setTextSize(20).setPadding(0,15,0,5).setFocusable(true) tv.getPaint().setFakeBoldText(true) layout.addView(tv) end
  local function addNormalText(txt) local tv = TextView(service).setText(txt).setTextSize(16).setPadding(0,0,0,15).setFocusable(true) layout.addView(tv) end
  addFakeHeading("TODAY'S DATE") addNormalText(todayDate)
  addFakeHeading("NAME") addNormalText(_G.userProfile.name)
  if #todayScores == 0 then
    addFakeHeading("TODAY'S RESULT") addNormalText("You have not practiced today yet. Complete a lesson today to see your today's progress here.")
    addFakeHeading("TOTAL DIAMONDS") addNormalText("You have " .. tostring(_G.userProfile.diamonds) .. " diamonds in total.")
  else
    addFakeHeading("TODAY'S PROGRESS") addNormalText("Today you completed " .. tostring(todayLessons) .. " lessons and " .. tostring(todayGames) .. " games. Total today: " .. tostring(#todayScores) .. " activities.")
    addFakeHeading("TODAY'S BEST SPEED") addNormalText("Today your best speed is " .. tostring(todayBestWpm) .. " words per minute.")
    addFakeHeading("TODAY'S BEST ACCURACY") addNormalText("Today your best accuracy is " .. tostring(todayBestAcc) .. " percent.")
    addFakeHeading("TOTAL DIAMONDS") addNormalText("You have " .. tostring(_G.userProfile.diamonds) .. " diamonds in total. Keep practicing to earn more.")
    addFakeHeading("TODAY'S SCORES - SWIPE TO READ")
    for i = 1, #todayScores do addFakeHeading("TODAY'S SCORE " .. tostring(i)) addNormalText(todayScores[i]) end
  end
  addFakeHeading("TOTAL PROGRESS") addNormalText("In total you have completed " .. tostring(_G.userProfile.lessonsCompleted) .. " lessons. Your overall best speed is " .. tostring(_G.userProfile.bestWpm) .. " words per minute.")
  local sv = ScrollView(service).addView(layout)
  local btnBack = Button(service).setText("Back to Home") btnBack.setOnClickListener(function() clearUiState() _G.showMainUI() end) layout.addView(btnBack)
  dlg.setView(sv) applyOverlayFlags(dlg) dlg.show()
  if #todayScores == 0 then bgSpeak("Today's progress. " .. _G.userProfile.name .. ". You have not practiced today yet. Complete a lesson today.") else bgSpeak("Today's progress. " .. _G.userProfile.name .. ". Today you completed " .. tostring(todayLessons) .. " lessons and " .. tostring(todayGames) .. " games. Today your best speed is " .. tostring(todayBestWpm) .. " words per minute. Swipe to read today's scores paragraph by paragraph.") end
end

showLessonCompletedDialog = function(finalWpm, finalAccuracy)
  playCustomAudio("Lesson completed.mp3", "Lesson completed!")
  local wpmText = "0" local accText = "100"
  if finalWpm ~= nil then wpmText = tostring(finalWpm) end
  if finalAccuracy ~= nil then accText = tostring(finalAccuracy) end
  local earned = saveScore(lessonsData[currentLessonIndex].title, finalWpm or 0, finalAccuracy or 100)
  mainHandler.postDelayed(Runnable({ run = function() bgSpeak("Lesson completed! Your speed is " .. wpmText .. " words per minute. Your accuracy is " .. accText .. " percent. You earned " .. tostring(earned) .. " diamonds. You now have " .. tostring(_G.userProfile.diamonds) .. " diamonds.") end }), 1200)
  local compDialog = createManagedDialog("LESSON_COMPLETED") if compDialog == nil then return end
  compDialog.setTitle("Lesson Completed!")
  local lay = LinearLayout(service).setOrientation(1).setPadding(30, 30, 30, 30)
  local txt = TextView(service).setText("Congratulations " .. _G.userProfile.name .. "! You have finished the lesson.\n\nSpeed: " .. wpmText .. " words per minute\nAccuracy: " .. accText .. "%\nDiamonds Earned: " .. tostring(earned) .. "\nTotal Diamonds: " .. tostring(_G.userProfile.diamonds) .. "\n\nYour score is saved.").setTextSize(16).setPadding(0, 0, 0, 20) lay.addView(txt)
  if currentLessonIndex < #lessonsData then local btnNext = Button(service).setText("Go to Next Lesson") btnNext.setOnClickListener(function() clearUiState() currentLessonIndex = currentLessonIndex + 1 showLessonInstruction(currentLessonIndex) end) lay.addView(btnNext) end
  local btnHome = Button(service).setText("Back to Home") btnHome.setOnClickListener(function() clearUiState() _G.showMainUI() end) lay.addView(btnHome)
  compDialog.setView(lay) applyOverlayFlags(compDialog) compDialog.show()
end

local function calculateResult()
  local elapsedSeconds = os.clock() - lessonStartTime if elapsedSeconds < 1 then elapsedSeconds = 1 end
  local elapsedMinutes = elapsedSeconds / 60
  local totalTyped = totalCorrectChars + totalWrongChars
  local accuracy = 100 if totalTyped > 0 then accuracy = math.floor((totalCorrectChars / totalTyped) * 100 + 0.5) end
  local wpm = math.floor(((totalCorrectChars / 5) / elapsedMinutes) + 0.5)
  return wpm, accuracy
end

showLessonInstruction = function(lessonIdx)
  currentLessonIndex = lessonIdx or 1
  local lesson = lessonsData[currentLessonIndex]
  local insDialog = createManagedDialog("INSTRUCTION") if insDialog == nil then return end
  insDialog.setTitle("Teacher Instruction - " .. lesson.title)
  local layout = LinearLayout(service).setOrientation(LinearLayout.VERTICAL).setPadding(40,40,40,40)
  local function addFakeHeading(txt) local tv = TextView(service).setText(txt).setTextSize(20).setPadding(0,15,0,5).setFocusable(true) tv.getPaint().setFakeBoldText(true) layout.addView(tv) end
  local function addNormalText(txt) local tv = TextView(service).setText(txt).setTextSize(16).setPadding(0,0,0,15).setFocusable(true) layout.addView(tv) end
  addFakeHeading("LESSON") addNormalText(lesson.title)
  addFakeHeading("TEACHER INSTRUCTION") addNormalText(lesson.instruction)
  addFakeHeading("HOW TO START") addNormalText("Swipe to read the instruction paragraph by paragraph. When you are ready, press Start Lesson button at the bottom. Keep your fingers on home row and do not look at keyboard.")
  addFakeHeading("YOUR TASK") addNormalText("In this lesson you will type " .. tostring(#lesson.tasks) .. " tasks. Each task you will type 3 times.")
  local sv = ScrollView(service).addView(layout)
  local btnStart = Button(service).setText("Start Lesson").setBackgroundColor(0xFF4CAF50).setTextColor(0xFFFFFFFF)
  btnStart.setOnClickListener(function() clearUiState() startTypingLesson(currentLessonIndex) end) layout.addView(btnStart)
  local btnBack = Button(service).setText("Back to Lessons") btnBack.setOnClickListener(function() clearUiState() openLessonList() end) layout.addView(btnBack)
  insDialog.setView(sv) applyOverlayFlags(insDialog) insDialog.show()
  bgSpeak("Teacher instruction. " .. lesson.instruction .. " Swipe to read paragraph by paragraph. Press Start Lesson when you are ready.")
end

startTypingLesson = function(lessonIdx)
  currentLessonIndex = lessonIdx or 1
  currentTaskList = lessonsData[currentLessonIndex].tasks
  currentTaskIndex = 1 taskRepeatCount = 0 lessonStartTime = os.clock() totalCorrectChars = 0 totalWrongChars = 0 prevInputLen = 0 lastAnnouncedWrong = "" isAutoDeleting = false
  local practiceDialog = createManagedDialog("PRACTICE") if practiceDialog == nil then return end
  practiceDialog.setTitle(lessonsData[currentLessonIndex].title)
  local lay = LinearLayout(service).setOrientation(1).setPadding(30, 30, 30, 30)
  local targetTask = currentTaskList[currentTaskIndex]
  local promptTxt = TextView(service).setText("Type: " .. targetTask).setTextSize(22).setTextColor(0xFF4CAF50)
  local editBox = EditText(service).setHint("Type here...")
  local btnEndLesson = Button(service).setText("Close Lesson").setBackgroundColor(0xFFF44336).setTextColor(0xFFFFFFFF)
  btnEndLesson.setOnClickListener(function() if lessonTimer ~= nil then mainHandler.removeCallbacks(lessonTimer) end bgSpeak("Lesson closed.") clearUiState() _G.showMainUI() end)
  lay.addView(promptTxt) lay.addView(editBox) lay.addView(btnEndLesson)
  if lessonTimer ~= nil then mainHandler.removeCallbacks(lessonTimer) end
  lessonTimer = Runnable({ run = function() bgSpeak(tostring(lessonTimeMinutes) .. " minutes time is up! Lesson practice finished.") clearUiState() _G.showMainUI() end })
  mainHandler.postDelayed(lessonTimer, lessonTimeMinutes * 60000)
  bgSpeak("Now type " .. getSpeakText(lessonsData[currentLessonIndex], targetTask))
  local textWatcher = luajava.createProxy("android.text.TextWatcher", {
    afterTextChanged = function(s) end, beforeTextChanged = function(s, start, count, after) end,
    onTextChanged = function(s, start, before, count)
      if isAutoDeleting then return end
      local input = tostring(s):lower()
      local currentTarget = currentTaskList[currentTaskIndex]
      local newLen = #input
      if newLen > prevInputLen and newLen > 0 then
        local added = newLen - prevInputLen
        local expectedPart = string.sub(currentTarget, 1, newLen)
        if input == expectedPart then totalCorrectChars = totalCorrectChars + added
        else
          totalWrongChars = totalWrongChars + added
          local correctPos = prevInputLen + 1
          local correctLetter = string.sub(currentTarget, correctPos, correctPos)
          local wrongKey = input .. "|" .. correctLetter
          if wrongKey ~= lastAnnouncedWrong then lastAnnouncedWrong = wrongKey if _G.prefs.getBoolean("speak_errors", true) then bgSpeak("Wrong letter. Type " .. correctLetter .. ". " .. getKeyPosition(correctLetter)) end end
          local keepText = string.sub(input, 1, prevInputLen)
          isAutoDeleting = true
          mainHandler.post(Runnable({ run = function() editBox.setText(keepText) pcall(function() editBox.setSelection(#keepText) end) isAutoDeleting = false end }))
          return
        end
      end
      prevInputLen = newLen
      if input == currentTarget then
        taskRepeatCount = taskRepeatCount + 1
        mainHandler.post(Runnable({ run = function() editBox.setText("") end }))
        prevInputLen = 0 lastAnnouncedWrong = ""
        if taskRepeatCount >= 3 then
          taskRepeatCount = 0 currentTaskIndex = currentTaskIndex + 1
          if currentTaskIndex > #currentTaskList then
            if lessonTimer ~= nil then mainHandler.removeCallbacks(lessonTimer) end
            local finalWpm, finalAccuracy = calculateResult() clearUiState() showLessonCompletedDialog(finalWpm, finalAccuracy) return
          else local nextTask = currentTaskList[currentTaskIndex] bgSpeak("Task completed. Next task is: " .. getSpeakText(lessonsData[currentLessonIndex], nextTask)) promptTxt.setText("Type: " .. nextTask) end
        else bgSpeak("Good! Now type " .. getSpeakText(lessonsData[currentLessonIndex], currentTarget) .. " again.") end
      end
    end
  })
  editBox.addTextChangedListener(textWatcher)
  practiceDialog.setView(lay) applyOverlayFlags(practiceDialog) practiceDialog.show()
  editBox.requestFocus()
  mainHandler.postDelayed(Runnable({ run = function() local imm = service.getSystemService(Context.INPUT_METHOD_SERVICE) if imm ~= nil then imm.showSoftInput(editBox, InputMethodManager.SHOW_IMPLICIT) end end }), 300)
end

local function showGameResult(gameTitle, points, message)
  playCustomAudio("Lesson completed.mp3", "Game completed!")
  saveGameScore(gameTitle, points)
  local dlg = createManagedDialog("GAME_RESULT") if dlg == nil then return end
  dlg.setTitle("Game Finished!")
  local lay = LinearLayout(service).setOrientation(1).setPadding(30, 30, 30, 30)
  local txt = TextView(service).setText(message .. "\n\nPoints: " .. tostring(points) .. "\nDiamonds left: " .. tostring(_G.userProfile.diamonds) .. "\nYour game score is saved in your profile.").setTextSize(16).setPadding(0, 0, 0, 20) lay.addView(txt)
  local btnAgain = Button(service).setText("Play Again") btnAgain.setOnClickListener(function() clearUiState() openGamesWithWarning() end) lay.addView(btnAgain)
  local btnHome = Button(service).setText("Back to Home") btnHome.setOnClickListener(function() clearUiState() _G.showMainUI() end) lay.addView(btnHome)
  dlg.setView(lay) applyOverlayFlags(dlg) dlg.show()
  mainHandler.postDelayed(Runnable({ run = function() bgSpeak(message .. " Your points are " .. tostring(points) .. ". Your score is saved.") end }), 1000)
end

local function startTypingGame(gameIdx, gameTitle, targetList, totalRounds)
  gameScore = 0 gameRound = 1
  local dlg = createManagedDialog("GAME_PLAY") if dlg == nil then return end
  dlg.setTitle(gameTitle)
  local lay = LinearLayout(service).setOrientation(1).setPadding(30, 30, 30, 30)
  local promptTxt = TextView(service).setText("Round 1").setTextSize(22).setTextColor(0xFF4CAF50)
  local editBox = EditText(service).setHint("Type here...")
  local btnClose = Button(service).setText("Close Game").setBackgroundColor(0xFFF44336).setTextColor(0xFFFFFFFF)
  btnClose.setOnClickListener(function() clearUiState() _G.showMainUI() end)
  lay.addView(promptTxt) lay.addView(editBox) lay.addView(btnClose)
  local function nextRound()
    if gameRound > totalRounds then clearUiState() showGameResult(gameTitle, gameScore, "Excellent! Game finished. You got " .. tostring(gameScore) .. " points.") return end
    gameTarget = targetList[gameRound]
    promptTxt.setText("Round " .. tostring(gameRound) .. " - Type: " .. gameTarget)
    bgSpeak("Round " .. tostring(gameRound) .. ". Find and type " .. getSpeakText({spell=true}, gameTarget))
  end
  local watcher = luajava.createProxy("android.text.TextWatcher", {
    afterTextChanged = function(s) end, beforeTextChanged = function(s, start, count, after) end,
    onTextChanged = function(s, start, before, count)
      local input = tostring(s):lower()
      if input == gameTarget then
        gameScore = gameScore + 10 bgSpeak("Excellent! Correct! You got 10 points.") gameRound = gameRound + 1
        mainHandler.post(Runnable({ run = function() editBox.setText("") end }))
        mainHandler.postDelayed(Runnable({ run = function() nextRound() end }), 800)
      elseif #input > #gameTarget or (#input > 0 and string.sub(gameTarget, 1, #input) ~= input) then
        bgSpeak("Wrong. Type " .. gameTarget)
        mainHandler.post(Runnable({ run = function() editBox.setText("") end }))
      end
    end
  })
  editBox.addTextChangedListener(watcher)
  dlg.setView(lay) applyOverlayFlags(dlg) dlg.show() editBox.requestFocus() nextRound()
end

local function startWordCatchGame()
  gameScore = 0 gameRound = 1
  local words = { "school", "book", "water", "friend", "house", "mother", "table", "food" }
  local function showRound()
    if gameRound > 5 then clearUiState() showGameResult("Game 3: Word Catch", gameScore, "Word Catch finished!") return end
    local target = words[gameRound]
    local dlg = createManagedDialog("GAME_CATCH") if dlg == nil then return end
    dlg.setTitle("Game 3: Word Catch - Round " .. tostring(gameRound))
    local lay = LinearLayout(service).setOrientation(1).setPadding(30, 30, 30, 30)
    local txt = TextView(service).setText("Listen and catch the word: " .. target).setTextSize(18).setPadding(0, 0, 0, 20) lay.addView(txt)
    local choices = { target, words[(gameRound % 8) + 1], words[((gameRound + 3) % 8) + 1] }
    local opts = { choices[2], choices[3], choices[1] }
    for _, opt in ipairs(opts) do
      local btn = Button(service).setText(opt)
      btn.setOnClickListener(function()
        if opt == target then gameScore = gameScore + 10 bgSpeak("Excellent! You caught " .. target) else bgSpeak("Wrong. The word was " .. target .. ". Try next one.") end
        gameRound = gameRound + 1 clearUiState() showRound()
      end)
      lay.addView(btn)
    end
    dlg.setView(lay) applyOverlayFlags(dlg) dlg.show()
    bgSpeak("Catch the word " .. target .. ". Tap the correct button.")
  end
  showRound()
end

local function startSpeedTapGame()
  gameScore = 0 gameTimeLeft = 30
  local letters = { "a", "s", "d", "f", "j", "k", "l", "h" }
  gameTarget = letters[math.random(1, #letters)]
  local dlg = createManagedDialog("GAME_SPEED") if dlg == nil then return end
  dlg.setTitle("Game 4: Speed Tap - 30 Seconds")
  local lay = LinearLayout(service).setOrientation(1).setPadding(30, 30, 30, 30)
  local promptTxt = TextView(service).setText("Type: " .. gameTarget).setTextSize(24).setTextColor(0xFF4CAF50)
  local timerTxt = TextView(service).setText("Time: 30").setTextSize(18)
  local editBox = EditText(service).setHint("Type fast!")
  lay.addView(timerTxt) lay.addView(promptTxt) lay.addView(editBox)
  dlg.setView(lay) applyOverlayFlags(dlg) dlg.show()
  bgSpeak("Speed Tap! Type " .. gameTarget .. " as fast as you can. 30 seconds start!")
  local function tick()
    gameTimeLeft = gameTimeLeft - 1 timerTxt.setText("Time: " .. tostring(gameTimeLeft))
    if gameTimeLeft <= 0 then clearUiState() showGameResult("Game 4: Speed Tap", gameScore, "Time up! You typed " .. tostring(gameScore) .. " letters in 30 seconds.") return end
    gameTimer = Runnable({ run = function() tick() end }) mainHandler.postDelayed(gameTimer, 1000)
  end
  gameTimer = Runnable({ run = function() tick() end }) mainHandler.postDelayed(gameTimer, 1000)
  local watcher = luajava.createProxy("android.text.TextWatcher", {
    afterTextChanged = function(s) end, beforeTextChanged = function(s, start, count, after) end,
    onTextChanged = function(s, start, before, count)
      local input = tostring(s):lower()
      if input == gameTarget then gameScore = gameScore + 1 gameTarget = letters[math.random(1, #letters)] promptTxt.setText("Type: " .. gameTarget) bgSpeak(gameTarget) mainHandler.post(Runnable({ run = function() editBox.setText("") end }))
      elseif #input > 0 then mainHandler.post(Runnable({ run = function() editBox.setText("") end })) end
    end
  })
  editBox.addTextChangedListener(watcher) editBox.requestFocus()
end

local function checkDiamondsAndStart(gameIdx)
  if _G.userProfile.diamonds < 10 then
    local dlg = createManagedDialog("NO_DIAMONDS") if dlg == nil then return end
    dlg.setTitle("Not Enough Diamonds")
    local lay = LinearLayout(service).setOrientation(1).setPadding(30, 30, 30, 30)
    local txt = TextView(service).setText("You need 10 Diamonds to play a game. You have " .. tostring(_G.userProfile.diamonds) .. " diamonds. Complete a lesson to earn diamonds. If accuracy is 90 to 100 percent, you get 10 diamonds.").setTextSize(16).setPadding(0, 0, 0, 20) lay.addView(txt)
    local btnOk = Button(service).setText("OK, I Got It") btnOk.setOnClickListener(function() clearUiState() _G.showMainUI() end) lay.addView(btnOk)
    local btnLessons = Button(service).setText("Go to Lessons") btnLessons.setOnClickListener(function() clearUiState() openLessonList() end) lay.addView(btnLessons)
    dlg.setView(lay) applyOverlayFlags(dlg) dlg.show()
    bgSpeak("You need 10 diamonds to play. You have " .. tostring(_G.userProfile.diamonds) .. " diamonds. Complete a lesson to earn diamonds.")
    return
  end
  _G.userProfile.diamonds = _G.userProfile.diamonds - 10
  saveProfile()
  bgSpeak("10 diamonds used. You have " .. tostring(_G.userProfile.diamonds) .. " diamonds left.")
  startGame(gameIdx)
end

startGame = function(gameIdx)
  if gameIdx == 1 then local letters = { "a", "s", "d", "f", "j", "k", "l", "h", "g", "e" } startTypingGame(1, "Game 1: Find The Letter", letters, 10)
  elseif gameIdx == 2 then local patterns = { "as", "sd", "df", "jk", "kl", "asdf", "jkl", "fdsa" } startTypingGame(2, "Game 2: Tap The Sound", patterns, 8)
  elseif gameIdx == 3 then startWordCatchGame()
  elseif gameIdx == 4 then startSpeedTapGame()
  elseif gameIdx == 5 then local day = tonumber(os.date("%d")) or 1 local challenges = { { "a", "s", "d", "f", "asdf" }, { "j", "k", "l", "h", "jkl" }, { "cat", "dog", "sun", "book", "school" }, { "read", "type", "fast", "good", "learn" }, } local pick = challenges[(day % 4) + 1] startTypingGame(5, "Game 5: Daily Challenge", pick, 5) end
end

openGamesList = function()
  playCustomAudio("Lesson started.mp3", nil)
  bgSpeak("Choose a game. One game costs 10 diamonds. You have " .. tostring(_G.userProfile.diamonds) .. " diamonds.")
  local dlg = createManagedDialog("GAMES") if dlg == nil then return end
  dlg.setTitle("Fun Games - 1 Game = 10 Diamonds - You have " .. tostring(_G.userProfile.diamonds))
  local lay = LinearLayout(service).setOrientation(1).setPadding(30, 30, 30, 30)
  for idx, gData in ipairs(gamesData) do local btn = Button(service).setText(gData.title) btn.setOnClickListener(function() clearUiState() checkDiamondsAndStart(idx) end) lay.addView(btn) end
  local btnBack = Button(service).setText("Back") btnBack.setOnClickListener(function() clearUiState() _G.showMainUI() end) lay.addView(btnBack)
  dlg.setView(lay) applyOverlayFlags(dlg) dlg.show()
end

openGamesWithWarning = function()
  if _G.userProfile.lessonsCompleted >= 12 then openGamesList() return end
  local dlg = createManagedDialog("GAME_WARNING") if dlg == nil then return end
  dlg.setTitle("Professional Notice")
  local lay = LinearLayout(service).setOrientation(1).setPadding(30, 30, 30, 30)
  local txt = TextView(service).setText("Notice: You have not completed all lessons.\n\nYou have completed " .. tostring(_G.userProfile.lessonsCompleted) .. " out of 12 lessons.\n\nYou can play this game, but be careful. For best results, please complete all lessons first. Games are for fun and practice, lessons are for learning.").setTextSize(16).setPadding(0, 0, 0, 20) lay.addView(txt)
  local btnOk = Button(service).setText("OK, I Got It").setBackgroundColor(0xFF4CAF50).setTextColor(0xFFFFFFFF)
  btnOk.setOnClickListener(function() clearUiState() openGamesList() end) lay.addView(btnOk)
  local btnCancel = Button(service).setText("Cancel").setBackgroundColor(0xFFF44336).setTextColor(0xFFFFFFFF)
  btnCancel.setOnClickListener(function() clearUiState() _G.showMainUI() end) lay.addView(btnCancel)
  dlg.setView(lay) applyOverlayFlags(dlg) dlg.show()
  bgSpeak("Professional notice. You have not completed all lessons. You have completed " .. tostring(_G.userProfile.lessonsCompleted) .. " out of 12 lessons. You can play this game but be careful. Press OK, I Got It to continue, or Cancel to go back.")
end

openTtsEngineSelector = function()
  local ttsDialog = createManagedDialog("TTS_SELECT") if ttsDialog == nil then return end
  ttsDialog.setTitle("Select TTS Engine")
  local lay = LinearLayout(service).setOrientation(1).setPadding(30, 30, 30, 30)
  local installedEngines = {}
  pcall(function() if ttsEngine ~= nil then local engines = ttsEngine.getEngines() local iterator = engines.iterator() while iterator.hasNext() do local engineInfo = iterator.next() table.insert(installedEngines, { label = engineInfo.label, name = engineInfo.name }) end end end)
  if #installedEngines == 0 then local txt = TextView(service).setText("No extra TTS engines found or default engine in use.").setTextSize(15) lay.addView(txt)
  else for _, eng in ipairs(installedEngines) do local btn = Button(service).setText(eng.label) btn.setOnClickListener(function() _G.prefs.edit().putString("selected_tts_engine", eng.name).commit() initTts(function() bgSpeak("Engine Changed to " .. eng.label) end) clearUiState() openSettings() end) lay.addView(btn) end end
  local btnBack = Button(service).setText("Cancel") btnBack.setOnClickListener(function() clearUiState() openSettings() end) lay.addView(btnBack)
  ttsDialog.setView(lay) applyOverlayFlags(ttsDialog) ttsDialog.show()
end

-- ==================== [SETTINGS - TTS SPEED + PITCH SLIDER + MORE SETTINGS] ====================
openSettings = function()
  local settingsDialog = createManagedDialog("SETTINGS") if settingsDialog == nil then return end
  settingsDialog.setTitle("Settings - Voice and App")
  local scroll = ScrollView(service)
  local lay = LinearLayout(service).setOrientation(LinearLayout.VERTICAL).setPadding(40,40,40,40)

  local function addHeading(txt)
    local tv = TextView(service).setText(txt).setTextSize(20).setPadding(0,20,0,5).setFocusable(true)
    tv.getPaint().setFakeBoldText(true)
    lay.addView(tv)
  end
  local function addText(txt)
    local tv = TextView(service).setText(txt).setTextSize(15).setPadding(0,0,0,10).setFocusable(true)
    lay.addView(tv)
  end

  local btnTts = Button(service).setText("Select Installed TTS Engine")
  btnTts.setOnClickListener(function() openTtsEngineSelector() end)
  lay.addView(btnTts)

  addHeading("TTS SPEED")
  local currentSpeed = _G.prefs.getFloat("tts_speed", 1.0)
  local speedLabel = TextView(service).setText("Speed: " .. string.format("%.1f", currentSpeed) .. "x - Slide to increase or decrease").setTextSize(16).setFocusable(true)
  lay.addView(speedLabel)
  local speedSeek = SeekBar(service)
  speedSeek.setMax(150)
  speedSeek.setProgress(math.floor((currentSpeed - 0.5) * 100))
  speedSeek.setOnSeekBarChangeListener(luajava.createProxy("android.widget.SeekBar$OnSeekBarChangeListener", {
    onProgressChanged = function(sb, progress, fromUser)
      local newSpeed = 0.5 + (progress / 100)
      speedLabel.setText("Speed: " .. string.format("%.1f", newSpeed) .. "x")
      _G.prefs.edit().putFloat("tts_speed", newSpeed).commit()
      applyTtsSettings()
    end,
    onStartTrackingTouch = function(sb) end,
    onStopTrackingTouch = function(sb)
      local newSpeed = _G.prefs.getFloat("tts_speed", 1.0)
      bgSpeak("Speed " .. string.format("%.1f", newSpeed) .. "x")
    end
  }))
  lay.addView(speedSeek)
  addText("Left = Slow 0.5x, Middle = Normal 1.0x, Right = Fast 2.0x")

  addHeading("TTS PITCH")
  local currentPitch = _G.prefs.getFloat("tts_pitch", 1.0)
  local pitchLabel = TextView(service).setText("Pitch: " .. string.format("%.1f", currentPitch) .. " - Slide to increase or decrease").setTextSize(16).setFocusable(true)
  lay.addView(pitchLabel)
  local pitchSeek = SeekBar(service)
  pitchSeek.setMax(150)
  pitchSeek.setProgress(math.floor((currentPitch - 0.5) * 100))
  pitchSeek.setOnSeekBarChangeListener(luajava.createProxy("android.widget.SeekBar$OnSeekBarChangeListener", {
    onProgressChanged = function(sb, progress, fromUser)
      local newPitch = 0.5 + (progress / 100)
      pitchLabel.setText("Pitch: " .. string.format("%.1f", newPitch))
      _G.prefs.edit().putFloat("tts_pitch", newPitch).commit()
      applyTtsSettings()
    end,
    onStartTrackingTouch = function(sb) end,
    onStopTrackingTouch = function(sb)
      local newPitch = _G.prefs.getFloat("tts_pitch", 1.0)
      bgSpeak("Pitch " .. string.format("%.1f", newPitch))
    end
  }))
  lay.addView(pitchSeek)
  addText("Left = Low Voice 0.5, Middle = Normal 1.0, Right = High Voice 2.0")

  local btnTest = Button(service).setText("Test Voice - Listen Now").setBackgroundColor(0xFF2196F3).setTextColor(0xFFFFFFFF)
  btnTest.setOnClickListener(function() bgSpeak("Hello " .. _G.userProfile.name .. ". This is your new voice speed and pitch. How do you like it?") end)
  lay.addView(btnTest)

  addHeading("MORE SETTINGS")

  local sKey = Switch(service).setText("Speak Key Press").setChecked(_G.prefs.getBoolean("key_feedback", true)).setFocusable(true)
  lay.addView(sKey)
  local sErr = Switch(service).setText("Announce Spelling Errors").setChecked(_G.prefs.getBoolean("speak_errors", true)).setFocusable(true)
  lay.addView(sErr)
  local sWelcome = Switch(service).setText("Auto Play Welcome Audio").setChecked(_G.prefs.getBoolean("auto_welcome", true)).setFocusable(true)
  lay.addView(sWelcome)
  local sDiamonds = Switch(service).setText("Announce Diamonds After Lesson").setChecked(_G.prefs.getBoolean("announce_diamonds", true)).setFocusable(true)
  lay.addView(sDiamonds)
  local sVibrate = Switch(service).setText("Vibrate on Correct Answer").setChecked(_G.prefs.getBoolean("vibrate_correct", false)).setFocusable(true)
  lay.addView(sVibrate)

  addHeading("LESSON TIME")
  local timeLabel = TextView(service).setText("Lesson Time: " .. tostring(lessonTimeMinutes) .. " minutes").setTextSize(16).setFocusable(true)
  lay.addView(timeLabel)
  local timeSeek = SeekBar(service)
  timeSeek.setMax(2)
  if lessonTimeMinutes == 10 then timeSeek.setProgress(1) elseif lessonTimeMinutes == 15 then timeSeek.setProgress(2) else timeSeek.setProgress(0) end
  timeSeek.setOnSeekBarChangeListener(luajava.createProxy("android.widget.SeekBar$OnSeekBarChangeListener", {
    onProgressChanged = function(sb, progress, fromUser)
      local mins = 5 if progress == 1 then mins = 10 elseif progress == 2 then mins = 15 end
      timeLabel.setText("Lesson Time: " .. tostring(mins) .. " minutes")
      lessonTimeMinutes = mins
    end,
    onStartTrackingTouch = function(sb) end,
    onStopTrackingTouch = function(sb) bgSpeak("Lesson time " .. tostring(lessonTimeMinutes) .. " minutes") end
  }))
  lay.addView(timeSeek)
  addText("Left = 5 minutes, Middle = 10 minutes, Right = 15 minutes")

  local btnResetVoice = Button(service).setText("Reset Voice to Normal 1.0x / 1.0 Pitch")
  btnResetVoice.setOnClickListener(function()
    _G.prefs.edit().putFloat("tts_speed", 1.0).putFloat("tts_pitch", 1.0).commit()
    speedSeek.setProgress(50) pitchSeek.setProgress(50)
    speedLabel.setText("Speed: 1.0x") pitchLabel.setText("Pitch: 1.0")
    applyTtsSettings()
    bgSpeak("Voice reset to normal.")
  end)
  lay.addView(btnResetVoice)

  local btnSave = Button(service).setText("SAVE SETTINGS").setBackgroundColor(0xFF4CAF50).setTextColor(0xFFFFFFFF)
  btnSave.setOnClickListener(function()
    _G.prefs.edit().putBoolean("key_feedback", sKey.isChecked()).putBoolean("speak_errors", sErr.isChecked()).putBoolean("auto_welcome", sWelcome.isChecked()).putBoolean("announce_diamonds", sDiamonds.isChecked()).putBoolean("vibrate_correct", sVibrate.isChecked()).putInt("lesson_time_min", lessonTimeMinutes).commit()
    applyTtsSettings()
    bgSpeak("Settings Saved. Speed " .. string.format("%.1f", _G.prefs.getFloat("tts_speed", 1.0)) .. "x, Pitch " .. string.format("%.1f", _G.prefs.getFloat("tts_pitch", 1.0)) .. ", Lesson time " .. tostring(lessonTimeMinutes) .. " minutes.")
    clearUiState() _G.showMainUI()
  end)
  lay.addView(btnSave)
  local btnBack = Button(service).setText("Back") btnBack.setOnClickListener(function() clearUiState() _G.showMainUI() end) lay.addView(btnBack)

  scroll.addView(lay)
  settingsDialog.setView(scroll) applyOverlayFlags(settingsDialog) settingsDialog.show()
  bgSpeak("Settings. Swipe to find TTS Speed slider, TTS Pitch slider, and more settings.")
end

openAboutApp = function()
  local aboutDialog = createManagedDialog("ABOUT") if aboutDialog == nil then return end
  aboutDialog.setTitle("About Talking Typer")
  local lay = LinearLayout(service).setOrientation(1).setPadding(30, 30, 30, 30)
  local txt = TextView(service).setText("Talking Typer Version 1.0\n\n12 Lessons + 5 Fun Games. An accessible typing tutor for visually impaired users to improve typing speed, accuracy, and spelling. Earn diamonds by accuracy, use diamonds to play games.").setTextSize(15).setTextColor(0xFFFFFFFF)
  local btnShare = Button(service).setText("Share via WhatsApp") btnShare.setOnClickListener(function() shareViaWhatsApp() end)
  local btnOk = Button(service).setText("OK") btnOk.setOnClickListener(function() clearUiState() _G.showMainUI() end)
  lay.addView(txt, LinearLayout.LayoutParams(-1, -2)) lay.addView(btnShare) lay.addView(btnOk)
  aboutDialog.setView(lay) applyOverlayFlags(aboutDialog) aboutDialog.show()
end

openLessonList = function()
  playCustomAudio("Lesson started.mp3", nil) bgSpeak("Choose lesson")
  local lessonDialog = createManagedDialog("LESSONS") if lessonDialog == nil then return end
  lessonDialog.setTitle("Select Lesson - 12 Lessons")
  local lay = LinearLayout(service).setOrientation(1).setPadding(30, 30, 30, 30)
  for idx, lData in ipairs(lessonsData) do local btnLesson = Button(service).setText(lData.title) btnLesson.setOnClickListener(function() clearUiState() showLessonInstruction(idx) end) lay.addView(btnLesson) end
  local btnBack = Button(service).setText("Back") btnBack.setOnClickListener(function() clearUiState() _G.showMainUI() end) lay.addView(btnBack)
  lessonDialog.setView(lay) applyOverlayFlags(lessonDialog) lessonDialog.show()
end

_G.showMainUI = function()
  local mainDialog = createManagedDialog("MAIN") if mainDialog == nil then return true end
  mainDialog.setTitle("Talking Typer - Welcome " .. _G.userProfile.name .. " - Diamonds: " .. tostring(_G.userProfile.diamonds))
  local layout = { LinearLayout; orientation = "vertical"; padding = "30dp";
    { Button; id = "btnLessons"; text = "Open Lesson List - 12 Lessons"; textSize = "16sp"; layout_width = "fill"; layout_marginBottom = "15dp"; };
    { Button; id = "btnGames"; text = "Fun Games - 5 Games - 10 Diamonds Each"; textSize = "16sp"; layout_width = "fill"; layout_marginBottom = "15dp"; backgroundColor = 0xFF2196F3; };
    { Button; id = "btnProfile"; text = "View My Profile"; textSize = "16sp"; layout_width = "fill"; layout_marginBottom = "15dp"; };
    { Button; id = "btnProgress"; text = "Check Daily Progress"; textSize = "16sp"; layout_width = "fill"; layout_marginBottom = "15dp"; };
    { Button; id = "btnSettings"; text = "Settings"; textSize = "16sp"; layout_width = "fill"; layout_marginBottom = "15dp"; };
    { Button; id = "btnAbout"; text = "About"; textSize = "16sp"; layout_width = "fill"; layout_marginBottom = "15dp"; };
    { Button; id = "btnExit"; text = "Exit"; textSize = "16sp"; layout_width = "fill"; backgroundColor = 0xFFF44336; };
  }
  local views = {} local view = loadlayout(layout, views)
  views.btnLessons.setOnClickListener(function() openLessonList() end)
  views.btnGames.setOnClickListener(function() openGamesWithWarning() end)
  views.btnProfile.setOnClickListener(function() showProfileDialog() end)
  views.btnProgress.setOnClickListener(function() showDailyProgressDialog() end)
  views.btnSettings.setOnClickListener(function() openSettings() end)
  views.btnAbout.setOnClickListener(function() openAboutApp() end)
  views.btnExit.setOnClickListener(function() if lessonTimer ~= nil then mainHandler.removeCallbacks(lessonTimer) end clearUiState() bgSpeak("Talking Typer Closed.") end)
  mainDialog.setView(view) applyOverlayFlags(mainDialog) mainDialog.show() return true
end

_G.boot = function()
  initTts(function()
    if _G.prefs.getBoolean("auto_welcome", true) then playCustomAudio("Welcome.mp3", nil) end
    local has = loadProfile()
    if has then bgSpeak("Welcome back, " .. _G.userProfile.name .. ". Welcome to Talking Typer. You have " .. tostring(_G.userProfile.diamonds) .. " diamonds.") else bgSpeak("Welcome to Talking Typer.") end
  end)
  local hasProfile = loadProfile()
  if hasProfile then _G.showMainUI() else showCreateProfile() end
  return true
end

_G.boot()

-- ============================================================
-- AUTO UPDATE CODE - ADDED AT END - DO NOT REMOVE
-- Checks version.txt after 3 sec, shows Update dialog if new version
-- If no update, simply opens normally - No Error
-- ============================================================
pcall(function()
do
  local okHttp, HttpMod = pcall(function() return require "com.androlua.Http" end)
  if not okHttp then pcall(function() import "com.androlua.Http" end) end
  pcall(function() import "com.androlua.LuaDialog" end)
  pcall(function() import "android.widget.Toast" end)
  pcall(function() import "android.os.Handler" end)
  pcall(function() import "android.os.Looper" end)
  pcall(function() import "java.lang.Thread" end)
  pcall(function() import "java.lang.Runnable" end)
  pcall(function() import "java.lang.System" end)
  pcall(function() import "java.io.File" end)
  pcall(function() import "android.content.Context" end)

  local CURRENT_VERSION = "1.0"
  local VERSION_URL = "https://raw.githubusercontent.com/muhammadmohsinraza12346712467-eng/Talking-typer/main/Talking%20typer/version.txt"
  local UPDATE_CODE_URL = "https://raw.githubusercontent.com/muhammadmohsinraza12346712467-eng/Talking-typer/main/Talking%20typer/main.lua"
  local PLUGIN_PATH = (function() local src = debug.getinfo(1, "S").source return src and src:match("^@?(.*)$") or "" end)()
  local updateInProgress = false
  local prefsAU = (service or activity).getSharedPreferences("AutoUpdatePrefs", Context.MODE_PRIVATE)

  local function trimAU(s) if s == nil then return "" end return tostring(s):gsub("^%s*(.-)%s*$", "%1") end

  local function showUpdateErrorDialogAU(title, message)
    pcall(function()
      Handler(Looper.getMainLooper()).post(Runnable({ run = function()
        local errorDialog = LuaDialog(service or activity)
        errorDialog.setTitle(title)
        errorDialog.setMessage(message)
        errorDialog.setButton("OK", function() errorDialog.dismiss() end)
        errorDialog.show()
      end }))
    end)
  end

  local function checkAndShowNewFeaturesAU() end

  local function performUpdateAU(mainCode, onlineVersion)
    if not mainCode or trimAU(mainCode) == "" then showUpdateErrorDialogAU("Update Failed", "Main plugin code is empty.") return end
    updateInProgress = true
    local function updateProcess()
      local currentFileSrc = debug.getinfo(1, "S").source
      local currentFilePath = currentFileSrc and currentFileSrc:match("^@?(.*)$") or ""
      if currentFilePath ~= "" and currentFilePath ~= PLUGIN_PATH then pcall(function() os.rename(currentFilePath, PLUGIN_PATH) end) end
      local success = false
      local tempPath = PLUGIN_PATH .. ".temp_update"
      local f = io.open(tempPath, "w")
      if f then
        f:write(mainCode) f:close()
        local fileExists = io.open(PLUGIN_PATH, "r")
        if fileExists then fileExists:close()
          local delSuccess = pcall(function() os.remove(PLUGIN_PATH) end)
          if delSuccess then local renameSuccess = pcall(function() os.rename(tempPath, PLUGIN_PATH) end) if renameSuccess then success = true end end
        else
          local renameSuccess = pcall(function() os.rename(tempPath, PLUGIN_PATH) end) if renameSuccess then success = true end
        end
        if not success then pcall(function() os.remove(tempPath) end) end
      end
      if success then
        updateInProgress = false
        Handler(Looper.getMainLooper()).post(Runnable({ run = function()
          local successDialog = LuaDialog(service or activity)
          successDialog.setTitle("Update Successful")
          successDialog.setMessage("Successfully updated to the latest version.\n\nClick OK to restart and apply the update.")
          successDialog.setButton("OK", function()
            successDialog.dismiss()
            Handler(Looper.getMainLooper()).post(Runnable({ run = function()
              pcall(function() if _G.mainDialog then _G.mainDialog.dismiss() _G.mainDialog = nil end end)
              pcall(function() if _G.mainDlg then _G.mainDlg.dismiss() _G.mainDlg = nil end end)
              pcall(function() if _G.allDialogBox then _G.allDialogBox.dismiss() _G.allDialogBox = nil end end)
              pcall(function() if _G.alertDialogBox then _G.alertDialogBox.dismiss() _G.alertDialogBox = nil end end)
              pcall(function() if _G.dismissAllDialogs then _G.dismissAllDialogs() end end)
              pcall(function() if _G.dismissAll then _G.dismissAll() end end)
              pcall(function() if activity then activity.finish() end end)
            end }))
            Handler(Looper.getMainLooper()).postDelayed(Runnable({ run = function()
              prefsAU.edit().putString("lastShownVersion", "").apply()
              local pluginFile = io.open(PLUGIN_PATH, "r")
              if pluginFile then pluginFile:close() local func, err = loadfile(PLUGIN_PATH) if func then pcall(func) else Toast.makeText(service or activity, "Error reloading plugin: " .. tostring(err), Toast.LENGTH_SHORT).show() end end
            end }), 2000)
          end)
          successDialog.show()
        end }))
        return
      else
        updateInProgress = false
        showUpdateErrorDialogAU("Update Failed", "Update failed. Please try again.")
      end
    end
    local updateThread = Thread(Runnable{ run = updateProcess })
    updateThread.start()
  end

  local function checkUpdateAU()
    if updateInProgress then return end
    local timestamp = tostring(System.currentTimeMillis())
    pcall(function()
      Http.get(VERSION_URL .. "?t=" .. timestamp, function(code, response)
        if code == 200 and response then
          local onlineVersion = trimAU(response)
          if onlineVersion ~= CURRENT_VERSION then
            Http.get(UPDATE_CODE_URL .. "?t=" .. timestamp, function(code2, mainCode)
              if code2 == 200 and mainCode and trimAU(mainCode) ~= "" then
                Handler(Looper.getMainLooper()).post(Runnable({ run = function()
                  local updateAlertDlg = LuaDialog(service or activity)
                  updateAlertDlg.setTitle("Update Available!")
                  updateAlertDlg.setMessage("A new version (" .. onlineVersion .. ") is available.\nCurrent version: " .. CURRENT_VERSION .. "\n\nWould you like to update now?")
                  updateAlertDlg.setButton("Update Now", function()
                    updateAlertDlg.dismiss()
                    Toast.makeText(service or activity, "Downloading update...", Toast.LENGTH_SHORT).show()
                    performUpdateAU(mainCode, onlineVersion)
                  end)
                  updateAlertDlg.setButton2("Later", function() updateAlertDlg.dismiss() end)
                  updateAlertDlg.show()
                end }))
              end
            end)
          else
            checkAndShowNewFeaturesAU()
          end
        else
          checkAndShowNewFeaturesAU()
        end
      end)
    end)
  end

  Handler(Looper.getMainLooper()).postDelayed(Runnable({ run = function() pcall(checkUpdateAU) end }), 3000)
end
end)
-- END OF AUTO UPDATE CODE - TALKING TYPER VERSION 1.0 + AUTO UPDATE