require "import"
import "android.content.*"
import "android.hardware.*"
import "android.app.*"
import "android.os.*"
import "android.accessibilityservice.*"

local ctx = service or this or activity
if ctx == nil then return end

local prefs = ctx.getSharedPreferences("TALKING_TYPER_PREFS_V2", 0)
local lastShake = 0
local sm = ctx.getSystemService(Context.SENSOR_SERVICE)

local listener = SensorEventListener({onSensorChanged = function(event)
  if not prefs.getBoolean("use_command_hub", false) then return end
  local g = math.sqrt(event.values[0]^2 + event.values[1]^2 + event.values[2]^2)
  local limit = 11 - prefs.getInt("shake_sensitivity", 5)
  if limit < 2 then limit = 2 end
  local now = os.time()
  if math.abs(g - 9.8) > limit and now - lastShake >= 4 then
    lastShake = now
    pcall(function() ctx.getSystemService(Context.VIBRATOR_SERVICE).vibrate(200) end)
    pcall(function()
      local intent = ctx.getPackageManager().getLaunchIntentForPackage(ctx.getPackageName())
      intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
      intent.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP)
      intent.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
      intent.putExtra("shake_mic", true)
      ctx.startActivity(intent)
    end)
  end
end, onAccuracyChanged = function() end})

sm.registerListener(listener, sm.getDefaultSensor(1), SensorManager.SENSOR_DELAY_GAME)

function onAccessibilityEvent(event) end
function onInterrupt() end
function onDestroy() pcall(function() sm.unregisterListener(listener) end) end