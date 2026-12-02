# Usado só se o projeto voltar para CocoaPods; com Swift Package Manager
# ligado, vale o lumina_ocr/Package.swift.
Pod::Spec.new do |s|
  s.name             = 'lumina_ocr'
  s.version          = '0.1.0'
  s.summary          = 'OCR no aparelho (Apple Vision) do Lumina Finances.'
  s.description      = 'Canal lumina/ocr: reconhecimento de texto local com Vision.'
  s.homepage         = 'https://example.invalid/lumina'
  s.license          = { :type => 'Proprietary' }
  s.author           = { 'Lumina' => 'dev@example.invalid' }
  s.source           = { :path => '.' }
  s.source_files     = 'lumina_ocr/Sources/lumina_ocr/**/*.swift'
  s.ios.dependency 'Flutter'
  s.osx.dependency 'FlutterMacOS'
  s.ios.deployment_target = '15.0'
  s.osx.deployment_target = '12.0'
  s.frameworks = 'Vision', 'ImageIO'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.swift_version = '5.5'
end
