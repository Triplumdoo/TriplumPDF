inherited AppAppearancePage: TAppAppearancePage
  object LanguageLabel: TLabel
    Left = 20
    Top = 24
    FocusControl = LanguageCombo
  end
  object LanguageCombo: TComboBox
    Left = 124
    Top = 20
    Width = 280
    Style = csDropDownList
    TabOrder = 0
    OnChange = SelectionChanged
  end
  object ThemeLabel: TLabel
    Left = 20
    Top = 64
    FocusControl = ThemeCombo
  end
  object ThemeCombo: TComboBox
    Left = 124
    Top = 60
    Width = 280
    Style = csDropDownList
    TabOrder = 1
    OnChange = SelectionChanged
  end
  object ToolbarCheck: TCheckBox
    Left = 124
    Top = 104
    Width = 280
    Height = 24
    TabOrder = 2
    OnClick = SelectionChanged
  end
  object StatusBarCheck: TCheckBox
    Left = 124
    Top = 136
    Width = 280
    Height = 24
    TabOrder = 3
    OnClick = SelectionChanged
  end
  object ResetLayoutButton: TButton
    Left = 124
    Top = 176
    Width = 180
    Height = 28
    TabOrder = 4
    OnClick = ResetLayoutClick
  end
end
