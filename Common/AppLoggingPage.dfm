inherited AppLoggingPage: TAppLoggingPage
  object EnabledCheck: TCheckBox
    Left = 20
    Top = 20
    Width = 360
    TabOrder = 0
    OnClick = ValueChanged
  end
  object DaysLabel: TLabel
    Left = 20
    Top = 68
    FocusControl = DaysEdit
  end
  object DaysEdit: TEdit
    Left = 124
    Top = 64
    Width = 100
    TabOrder = 1
    OnChange = ValueChanged
  end
  object OpenFolderButton: TBitBtn
    Left = 20
    Top = 124
    Width = 150
    Height = 26
    Layout = blGlyphLeft
    Margin = -1
    Spacing = 4
    TabOrder = 2
    OnClick = OpenFolderClick
  end
end
