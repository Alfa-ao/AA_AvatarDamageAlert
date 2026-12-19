--------------------------------------------------------------------------------
-- Длительность этапов эффекта изменения прозрачности уведомления
local MESSAGE_FADE_IN_TIME_MS = 200
local MESSAGE_FADE_SOLID_TIME_MS = 3000
local MESSAGE_FADE_OUT_TIME_MS = 200
--------------------------------------------------------------------------------
-- Цепочка эффектов изменения прозрачности уведомления
local FADE_EFFECT_SEQUENCE = {
    { 0.0, 1.0, MESSAGE_FADE_IN_TIME_MS },
    { 1.0, 1.0, MESSAGE_FADE_SOLID_TIME_MS },
    { 1.0, 0.0, MESSAGE_FADE_OUT_TIME_MS },
}
--------------------------------------------------------------------------------
-- Общая длительность цепочки эффектов и задержка перед деактивацией
local FADE_EFFECT_TIME = MESSAGE_FADE_IN_TIME_MS + MESSAGE_FADE_SOLID_TIME_MS + MESSAGE_FADE_OUT_TIME_MS
local CLOSE_DELAY = FADE_EFFECT_TIME + 100
--------------------------------------------------------------------------------
-- Интервал проверки списка противников в миллисекундах
local CHECK_INTERVAL_MS = 100
-- Лимит показа игроков
local PLAYERS_LIMIT = 3
--------------------------------------------------------------------------------
local localization = common.GetLocalization()
--------------------------------------------------------------------------------
-- Склонение слова "противник"
local function GetPluralForm( count )
    local n10 = count % 10
    local n100 = count % 100

    if n10 == 1 and n100 ~= 11 then
        return GetAddonText( localization, "TEXT_ALERT1" )
    end

    return GetAddonText( localization, "TEXT_ALERT2" )
end
--------------------------------------------------------------------------------
Class( "DamageAlert", advWidgetObjectMonitor() )
--------------------------------------------------------------------------------
function DamageAlert:Init()
    self.deferredCallId = false
    self.updateTimerId = false
    self.inCombat = false
    self.enemies = {}

    advWidgetObjectMonitor.Init( self )
    
    self:CreateCustomHandlersTable( "Combat", false )
    -- Выкл RestartCheckTimer, PlayFadeEffectSequence + self.deferredCallId 
    --self:OnUnitDamageReceived { sourceId = 1, sourceName = ToWs( "MEGA_TEST" ) }

    return self
end
--------------------------------------------------------------------------------
function DamageAlert:Destroy()
    self:StopTimers()

    return advWidgetObjectMonitor.Destroy( self )
end
--------------------------------------------------------------------------------
-- Сброс отложенных вызовов
function DamageAlert:StopTimers()
    if self.deferredCallId then
        self:CancelDeferredCall( self.deferredCallId )
        self.deferredCallId = false
    end

    if self.updateTimerId then
        self:CancelDeferredCall( self.updateTimerId )
        self.updateTimerId = false
    end
end
--------------------------------------------------------------------------------
-- Обновление уведомления
function DamageAlert:Update()
    if self.deferredCallId then
        self:CancelDeferredCall( self.deferredCallId )
        self.deferredCallId = false
    end

    if not self.object then
        self:ClearValues()
        return advWidgetObjectMonitor.Update( self )
    end
    
    self:SetValuedText( self.object )
    self:PlayFadeEffectSequence( FADE_EFFECT_SEQUENCE )

    self.deferredCallId = self:DeferredCall( self.Close, CLOSE_DELAY )

    return advWidgetObjectMonitor.Update( self )
end
--------------------------------------------------------------------------------
-- Закрытие и очистка
function DamageAlert:Close()
    return self:Assign()
end
--------------------------------------------------------------------------------
-- Обновление текста уведомления
function DamageAlert:UpdateNotification()
    local count = table.size( self.enemies )

    if count == 0 then
        return self:Assign()
    end

    local vt = common.CreateValuedText {
        format = GetAddonText( localization, "ALERT_TEMPLATE" ),
        plural_form = GetPluralForm( count ),
        count = count,
        class1 = "alert-red-text",
        players = "alert-players-text",
    }

    local index = 1

    for _, enemy in pairs( self.enemies ) do
        vt:SetVal( "player" .. index, enemy.name )

        if index >= PLAYERS_LIMIT then
            break
        end

        index = index + 1
    end

    return self:Assign( vt )
end
--------------------------------------------------------------------------------
function DamageAlert:RestartCheckTimer()
    if self.updateTimerId then
        self:CancelDeferredCall( self.updateTimerId )
    end

    self.updateTimerId = self:DeferredCall( self.CheckEnemies, CHECK_INTERVAL_MS )
end
--------------------------------------------------------------------------------
-- Проверка списка противников и удаление
function DamageAlert:CheckEnemies()
    local currentTime = common.GetMks()
    local hasEnemies = false
    local removed = false

    self.updateTimerId = false

    for sourceId, data in pairs( self.enemies ) do
        if currentTime - data.lastHitTime > ( FADE_EFFECT_TIME * 1000 ) then
            self.enemies[ sourceId ] = nil
            removed = true
        else
            hasEnemies = true
        end
    end

    if removed then
        self:UpdateNotification()
    end

    if hasEnemies then
        self.updateTimerId = self:DeferredCall( self.CheckEnemies, CHECK_INTERVAL_MS )
    end
end
--------------------------------------------------------------------------------
-- Смена состояния боя
function DamageAlert:OnUpdateCombat( eventData )
    if self.inCombat == eventData.inCombat then return end

    self.inCombat = eventData.inCombat
    self:ToggleCombatEventHandlers( eventData.inCombat )

    if eventData.inCombat then return end

    self.enemies = {}
    self:StopTimers()

    return self:Assign()
end
--------------------------------------------------------------------------------
-- Обработка события получения урона
function DamageAlert:OnUnitDamageReceived( eventData )
    local sourceId = eventData.sourceId
    if not sourceId or not eventData.sourceName then return end
    
    self.enemies[ sourceId ] = {
        lastHitTime = common.GetMks(),
        name = eventData.sourceName,
    }

    self:UpdateNotification()
    self:RestartCheckTimer()
end
--------------------------------------------------------------------------------
-- Бой / Закончился
function DamageAlert:GetPassiveEventHandlers()
    return {
        {
            self.OnUpdateCombat,
            "EVENT_OBJECT_COMBAT_STATUS_CHANGED",
            { objectId = avatar.GetId() },
            { cfilter = true },
        },
    }
end
--------------------------------------------------------------------------------
-- Подпись события при вступлении в бой
function DamageAlert:GetCombatEventHandlers()
    return {
        {
            self.OnUnitDamageReceived,
            "EVENT_UNIT_DAMAGE_RECEIVED",
            { targetId = avatar.GetId() },
            { cfilter = true },
        },
    }
end