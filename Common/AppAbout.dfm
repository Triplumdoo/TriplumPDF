object AboutForm: TAboutForm
  Left = 0
  Top = 0
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'About'
  ClientHeight = 238
  ClientWidth = 430
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poMainFormCenter
  OnCreate = FormCreate
  TextHeight = 15
  object AppImage: TImage
    Left = 24
    Top = 24
    Width = 64
    Height = 64
    Center = True
    Proportional = True
    Stretch = True
  end
  object AppNameLabel: TLabel
    Left = 112
    Top = 24
    Width = 78
    Height = 21
    Caption = 'Application'
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -16
    Font.Name = 'Segoe UI'
    Font.Style = [fsBold]
    ParentFont = False
  end
  object VersionLabel: TLabel
    Left = 112
    Top = 51
    Width = 42
    Height = 15
    Caption = 'Version'
  end
  object DescriptionLabel: TLabel
    Left = 112
    Top = 78
    Width = 294
    Height = 30
    AutoSize = False
    Caption = 'Description'
    WordWrap = True
  end
  object CompanyLabel: TLabel
    Left = 112
    Top = 110
    Width = 69
    Height = 15
    Caption = 'Triplum doo'
  end
  object LicenseLabel: TLabel
    Left = 112
    Top = 133
    Width = 48
    Height = 15
    Caption = 'Freeware'
  end
  object Separator: TBevel
    Left = 24
    Top = 174
    Width = 382
    Height = 2
    Shape = bsTopLine
  end
  object OkButton: TButton
    Left = 331
    Top = 193
    Width = 75
    Height = 27
    Cancel = True
    Caption = 'OK'
    Default = True
    ModalResult = 1
    TabOrder = 0
  end
end
