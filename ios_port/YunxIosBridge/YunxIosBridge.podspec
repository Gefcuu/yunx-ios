Pod::Spec.new do |s|
  s.name             = 'YunxIosBridge'
  s.version          = '1.0.0'
  s.summary          = 'Native iOS bridge and Gopeed kernel for YunX'
  s.description      = 'Provides MethodChannel bridges (Gopeed, WKWebView cookies, file sharing, photo saving, deep links) for YunX on iOS.'
  s.homepage         = 'https://github.com/CYQawa/yunx_flutter'
  s.license          = { :type => 'AGPL-3.0' }
  s.author           = { 'YunX' => 'https://github.com/CYQawa/yunx_flutter' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*.swift'
  s.dependency       'Flutter'
  s.platform         = :ios, '14.0'
  s.swift_version    = '5.0'
  s.static_framework = true
  s.vendored_frameworks = 'Libgopeed.xcframework'
  s.frameworks       = 'UIKit', 'WebKit', 'Photos'
  s.libraries        = 'resolv'
end
