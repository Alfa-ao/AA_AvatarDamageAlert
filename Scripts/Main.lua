-- WidgetPanel нужен для прозрачного прокликивания
DamageAlert( mainForm.wtPanel.wtAlert ):Init()

mainForm.wtPanel:Register {
    wtReacting = mainForm.wtPanel.wtDragBottomRight,
    saveToConfig = true,
}