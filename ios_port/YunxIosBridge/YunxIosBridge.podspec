Pod::Spec.new do |s|
  s.name             = 'YunxIosBridge'
  s.version          = '1.0.0'
  s.summary          = 'Native iOS bridge and Gopeed kernel for YunX'
  s.description      = 'Provides MethodChannel bridges (Gopeed, WKWebView cookies, file sharing, photo saving, deep links) for YunX on iOS.'
  s.homepage         = 'https://github.com/cfbrgb/yunx-ios'
  s.license          = { :type => 'AGPL-3.0' }
  s.author           = { '告白' => 'https://github.com/cfbrgb/yunx-ios' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*.swift'
  s.dependency       'Flutter'
  s.platform         = :ios, '15.0'
  s.swift_version    = '5.0'
  s.static_framework = true
  s.vendored_frameworks = 'Libgopeed.xcframework'
  s.frameworks       = 'UIKit', 'WebKit', 'Photos', 'SafariServices'
  s.libraries        = 'resolv'
end
