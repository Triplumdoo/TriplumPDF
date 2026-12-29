object AppSettingsForm: TAppSettingsForm
  BorderStyle = bsDialog
  ClientWidth = 720
  ClientHeight = 400
  Position = poMainFormCenter
  object Navigation: TListBox
    Align = alLeft
    Width = 150
    TabOrder = 0
    OnClick = NavigationChange
  end
  object PagePanel: TPanel
    Align = alClient
    BevelOuter = bvNone
    TabOrder = 1
  end
  object ButtonPanel: TPanel
    Align = alBottom
    Height = 44
    BevelOuter = bvNone
    TabOrder = 2
    object DefaultsButton: TBitBtn
      Left = 0
      Top = 9
      Width = 150
      Height = 26
      TabOrder = 0
      OnClick = DefaultsClick
    end
    object OKButton: TBitBtn
      Left = 422
      Top = 9
      Width = 88
      Height = 26
      Default = True
      TabOrder = 1
      OnClick = ApplyClick
    end
    object ApplyButton: TBitBtn
      Left = 516
      Top = 9
      Width = 88
      Height = 26
      TabOrder = 2
      OnClick = ApplyClick
    end
    object CancelButton: TBitBtn
      Left = 610
      Top = 9
      Width = 96
      Height = 26
      Cancel = True
      ModalResult = 2
      TabOrder = 3
    end
  end
end
