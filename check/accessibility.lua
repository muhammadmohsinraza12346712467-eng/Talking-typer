require "import"
import "android.provider.Settings"
import "android.content.Intent"
import "android.net.Uri"

_G.isAccessibilityEnabled = function()
  local ok, result = pcall(function()
    local enabled = Settings.Secure.getString(service.getContentResolver(), Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES)
    if enabled == nil then return false end
    return enabled:find(service.getPackageName(), 1, true) ~= nil
  end)
  if ok then return result end
  return false
end

_G.openAccessibilitySettings = function()
  pcall(function()
    local intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    service.startActivity(intent)
  end)
end

_G.toggleCommandHub = function(isOn, isBoot)
  _G.prefs.edit().putBoolean("use_command_hub", isOn).commit()
end

_G.checkShakeIntent = function()
  pcall(function()
    local intent = service.getIntent()
    if intent ~= nil and intent.getBooleanExtra("shake", false) then
      if _G.prefs.getBoolean("use_command_hub", false) then
        postDelayed(function() _G.startListening() end, 800)
      end
    end
  end)
end