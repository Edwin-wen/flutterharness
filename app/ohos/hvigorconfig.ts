import fs from 'fs'
import path from 'path'
import { injectNativeModules } from 'flutter-hvigor-plugin';

// The official Flutter SDK rewrites `.flutter-plugins-dependencies` without an
// `ohos` key, because it does not know the platform. The OHOS hvigor plugin then
// calls `plugins.ohos.filter(...)` without a guard, so the next DevEco build dies
// with "TypeError: Cannot read properties of undefined (reading 'filter')".
//
// This bites whenever someone builds iOS/Android and then opens DevEco — which is
// the normal two-pipeline workflow. Repairing the list here keeps the IDE working;
// the authoritative content is still produced by `use_ohos && flutter pub get`.
function ensureOhosPluginList(flutterProjectPath: string): void {
  const file = path.join(flutterProjectPath, '.flutter-plugins-dependencies')
  if (!fs.existsSync(file)) {
    return
  }
  try {
    const document = JSON.parse(fs.readFileSync(file, 'utf-8'))
    if (document?.plugins === undefined) {
      return
    }
    if (!Array.isArray(document.plugins.ohos)) {
      document.plugins.ohos = []
      fs.writeFileSync(file, JSON.stringify(document), 'utf-8')
      console.warn(
        '[flutter-ohos] .flutter-plugins-dependencies had no ohos plugin list ' +
        '(the last pub get used the official SDK); added an empty one so hvigor ' +
        'can build. Run `use_ohos && flutter pub get` to populate the real list.',
      )
    }
  } catch (error) {
    console.warn('[flutter-ohos] could not repair .flutter-plugins-dependencies:', error)
  }
}

const flutterProjectPath = path.dirname(__dirname)
ensureOhosPluginList(flutterProjectPath)

injectNativeModules(__dirname, flutterProjectPath)
