Pod::Spec.new do |s|
  s.name = 'selavu_device'
  s.version = '1.0.0'
  s.summary = 'My Expense Tracker device services'
  s.description = 'Device-backed authenticated encryption and platform bridges.'
  s.homepage = 'https://example.invalid/selavu'
  s.license = { :type => 'MIT' }
  s.author = { 'My Expense Tracker' => 'local@example.invalid' }
  s.source = { :path => '.' }
  s.source_files = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform = :ios, '14.0'
  s.swift_version = '5.0'
end
