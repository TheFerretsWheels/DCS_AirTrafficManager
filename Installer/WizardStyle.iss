// Load fonts for this process only. Windows' normal fonts remain untouched.
function AddFontResourceEx(Path: string; Flags, Reserved: Integer): Integer;
  external 'AddFontResourceExW@gdi32.dll stdcall setuponly';
function RemoveFontResourceEx(Path: string; Flags, Reserved: Integer): Boolean;
  external 'RemoveFontResourceExW@gdi32.dll stdcall setuponly';

var
  TitleFace, BodyFace: String;

procedure ReleaseGuideFonts;
begin
  if TitleFace = 'Montserrat' then RemoveFontResourceEx(ExpandConstant('{tmp}\Montserrat.ttf'), 16, 0);
  if BodyFace = 'Source Sans 3' then RemoveFontResourceEx(ExpandConstant('{tmp}\SourceSans3.ttf'), 16, 0);
end;

// Keep the horizon and aircraft in frame, with the simulator strip outside the viewport.
procedure Scene(Page: TNewNotebookPage; Heading, Body: TNewStaticText; Shot: String);
var
  Viewport, Rule: TPanel;
  Picture: TBitmapImage;
  Tag: TNewStaticText;
  W, H, Margin: Integer;
begin
  W := Page.ClientWidth;
  H := Page.ClientHeight * 46 div 100;
  Margin := ScaleX(26);
  Viewport := TPanel.Create(WizardForm);
  Viewport.Parent := Page;
  Viewport.BevelOuter := bvNone;
  Viewport.SetBounds(0, 0, W, H);
  ExtractTemporaryFile(Shot);
  Picture := TBitmapImage.Create(WizardForm);
  Picture.Parent := Viewport;
  Picture.Bitmap.LoadFromFile(ExpandConstant('{tmp}\') + Shot);
  Picture.Stretch := True;
  Picture.AutoSize := False;
  Picture.SetBounds(0, (H - W * 9 div 16) div 2, W, W * 9 div 16);
  Rule := TPanel.Create(WizardForm);
  Rule.Parent := Page;
  Rule.BevelOuter := bvNone;
  Rule.Color := $1265D9;
  Rule.SetBounds(0, H, W, ScaleY(4));
  Tag := TNewStaticText.Create(WizardForm);
  Tag.Parent := Page;
  Tag.Font.Name := TitleFace;
  Tag.Font.Size := 9;
  Tag.Font.Style := [fsBold];
  Tag.Font.Color := $817568;
  Tag.Caption := 'DCS WORLD   /   MISSION EDITOR                                     v{#Version}    /    BY THEFERRETSWHEELS';
  Tag.AutoSize := False;
  Tag.SetBounds(Margin, H + ScaleY(17), W - 2 * Margin, ScaleY(21));
  Heading.AutoSize := False;
  Heading.Font.Name := TitleFace;
  Heading.Font.Size := 20;
  Heading.Font.Style := [fsBold];
  Heading.Font.Color := $2E2720;
  Heading.SetBounds(Margin, Tag.Top + Tag.Height + ScaleY(2), W - 2 * Margin, ScaleY(40));
  Body.AutoSize := False;
  Body.WordWrap := True;
  Body.Font.Name := BodyFace;
  Body.Font.Size := 11;
  Body.Font.Color := $332B25;
  Body.SetBounds(Margin, Heading.Top + Heading.Height + ScaleY(4), W - 2 * Margin,
    Page.ClientHeight - Heading.Top - Heading.Height - ScaleY(6));
end;

procedure ApplyGuideStyle;
var
  Mark: TNewStaticText;
begin
  ExtractTemporaryFile('Montserrat.ttf');
  ExtractTemporaryFile('SourceSans3.ttf');
  TitleFace := 'Segoe UI';
  BodyFace := 'Segoe UI';
  if AddFontResourceEx(ExpandConstant('{tmp}\Montserrat.ttf'),16,0) > 0 then TitleFace := 'Montserrat';
  if AddFontResourceEx(ExpandConstant('{tmp}\SourceSans3.ttf'),16,0) > 0 then BodyFace := 'Source Sans 3';
  Log('Setup fonts ' + TitleFace + ' / ' + BodyFace);
  WizardForm.Font.Name := BodyFace;
  WizardForm.Font.Color := $332B25;
  WizardForm.WizardBitmapImage.Visible := False;
  WizardForm.WizardBitmapImage2.Visible := False;
  WizardForm.WizardSmallBitmapImage.Visible := False;
  Scene(WizardForm.WelcomePage, WizardForm.WelcomeLabel1, WizardForm.WelcomeLabel2, '222412.bmp');
  Scene(WizardForm.FinishedPage, WizardForm.FinishedHeadingLabel, WizardForm.FinishedLabel, '224650.bmp');
  WizardForm.PageNameLabel.Font.Name := TitleFace;
  WizardForm.PageNameLabel.Font.Color := $1265D9;
  WizardForm.PageNameLabel.Font.Size := 12;
  WizardForm.PageNameLabel.AutoSize := False;
  WizardForm.PageDescriptionLabel.AutoSize := False;
  WizardForm.PageNameLabel.SetBounds(ScaleX(24), ScaleY(7),
    WizardForm.MainPanel.ClientWidth - ScaleX(112), ScaleY(24));
  WizardForm.PageDescriptionLabel.SetBounds(ScaleX(24), ScaleY(34),
    WizardForm.MainPanel.ClientWidth - ScaleX(112), ScaleY(22));
  WizardForm.PageDescriptionLabel.Font.Name := BodyFace;
  WizardForm.PageDescriptionLabel.Font.Color := $817568;
  Mark := TNewStaticText.Create(WizardForm);
  Mark.Parent := WizardForm.MainPanel;
  Mark.Font.Name := TitleFace;
  Mark.Font.Size := 11;
  Mark.Font.Style := [fsBold];
  Mark.Font.Color := $817568;
  Mark.Caption := 'v{#Version}';
  Mark.Left := WizardForm.MainPanel.ClientWidth - ScaleX(58);
  Mark.Top := ScaleY(17);
end;

// Place a full-width scene below the actual controls, leaving space for scaled labels.
procedure AddScene(Page: TWizardPage; TopEdge: Integer; Shot: String; Focus: Integer);
var
  Frame: TPanel;
  Art: TBitmapImage;
  W, H, ImageH: Integer;
begin
  W := Page.SurfaceWidth;
  H := Page.SurfaceHeight - TopEdge - ScaleY(4);
  if H < ScaleY(48) then exit;
  Frame := TPanel.Create(WizardForm);
  Frame.Parent := Page.Surface;
  Frame.BevelOuter := bvNone;
  Frame.SetBounds(0, TopEdge, W, H);
  ExtractTemporaryFile(Shot);
  Art := TBitmapImage.Create(WizardForm);
  Art.Parent := Frame;
  Art.AutoSize := False;
  Art.Stretch := True;
  Art.Bitmap.LoadFromFile(ExpandConstant('{tmp}\') + Shot);
  ImageH := W * 9 div 16;
  Art.SetBounds(0, -(ImageH - H) * Focus div 100, W, ImageH);
  Log(Format('Scene %s at %d, width %d, height %d', [Shot, TopEdge, W, H]));
end;
