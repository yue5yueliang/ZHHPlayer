Pod::Spec.new do |s|
  s.name             = 'ZHHPlayer'
  s.version          = '1.0.0-alpha.1'
  s.summary          = '纯 Swift 播放器框架：强类型播放会话、可替换内核与独立列表协调器。'

  s.description      = <<-DESC
ZHHPlayer 以 PlayerSession 为播放状态的唯一真相来源。
播放内核（PlayerEngine）、渲染视图（PlayerHost）与列表自动播放
（ListPlaybackCoordinator）彼此解耦，可按需组合。
                       DESC

  s.homepage         = 'https://github.com/yue5yueliang/ZHHPlayer'
  s.license          = { :type => 'MIT', :file => 'LICENSE' }
  s.author           = { '桃色三岁' => '136769890@qq.com' }
  s.source           = { :git => 'https://github.com/yue5yueliang/ZHHPlayer.git', :tag => s.version.to_s }

  s.ios.deployment_target = '15.0'
  s.swift_versions = ['5.5']

  # 隐私清单 + 默认图标；resource_bundles 避免覆盖宿主 App 清单
  s.resource_bundles = {
    'ZHHPlayer' => ['ZHHPlayer/Assets/**/*', 'ZHHPlayer/PrivacyInfo.xcprivacy']
  }

  # 默认 Source subspec：Development Pods 里单独一组源码树。
  # 旧实现保留在 ZHHPlayer/Legacy，不纳入编译；ijkplayer 依赖 IJKMediaFramework，暂不纳入。
  s.default_subspec = 'Source'

  s.subspec 'Source' do |ss|
    ss.source_files = 'ZHHPlayer/Classes/**/*.{swift}'
    ss.frameworks = 'UIKit', 'MediaPlayer', 'AVFoundation', 'AVKit', 'Network'
  end
end
