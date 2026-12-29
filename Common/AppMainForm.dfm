object AppMainForm: TAppMainForm
  Caption = 'Application'
  ClientWidth = 800
  ClientHeight = 520
  Menu = MainMenu
  Position = poScreenCenter
  object ClientPanel: TPanel
    Align = alClient
    BevelOuter = bvNone
    TabOrder = 0
  end
  object MainToolBar: TToolBar
    Align = alTop
    Height = 30
    Flat = True
    ButtonHeight = 24
    ButtonWidth = 28
    Images = CommandImages
    ShowHint = True
    TabOrder = 1
    object SettingsButton: TToolButton
      Action = ActSettings
    end
  end
  object MainStatusBar: TStatusBar
    Align = alBottom
    SimplePanel = True
  end
  object CommandImages: TImageList
    ColorDepth = cd32Bit
    Left = 40
    Top = 64
  end
  object Commands: TActionList
    Images = CommandImages
    Left = 88
    Top = 64
    object ActSettings: TAction
      ShortCut = 16572
      ImageIndex = 0
      OnExecute = StandardCommand
    end
    object ActHelp: TAction
      ShortCut = 112
      ImageIndex = 1
      OnExecute = StandardCommand
    end
    object ActAbout: TAction
      ImageIndex = 2
      OnExecute = StandardCommand
    end
    object ActExit: TAction
      ShortCut = 32883
      ImageIndex = 3
      OnExecute = StandardCommand
    end
    object ActToolbar: TAction
      OnExecute = StandardCommand
    end
    object ActStatusBar: TAction
      OnExecute = StandardCommand
    end
    object ActResetLayout: TAction
      OnExecute = StandardCommand
    end
  end
  object MainMenu: TMainMenu
    Images = CommandImages
    Left = 136
    Top = 64
    object MenuFile: TMenuItem
      object MenuExit: TMenuItem
        Action = ActExit
      end
    end
    object MenuEdit: TMenuItem
    end
    object MenuView: TMenuItem
      object MenuToolbar: TMenuItem
        Action = ActToolbar
        Visible = False
      end
      object MenuStatusBar: TMenuItem
        Action = ActStatusBar
        Visible = False
      end
      object MenuResetLayout: TMenuItem
        Action = ActResetLayout
        Visible = False
      end
    end
    object MenuTools: TMenuItem
    end
    object MenuSettings: TMenuItem
      Action = ActSettings
    end
    object MenuHelp: TMenuItem
      object MenuGuide: TMenuItem
        Action = ActHelp
      end
      object MenuAbout: TMenuItem
        Action = ActAbout
      end
    end
  end
end

