import { abilityAccessCtrl, common } from '@kit.AbilityKit'
import { createRingSdk, RingConfig, RingSdk, RingDevice, RingPacket } from '@v19/ring-sdk'

// Pass a RingConfig populated from the shared ring-config.json raw resource.
export class RingExample {
  private sdk: RingSdk
  constructor(config: RingConfig) { this.sdk = createRingSdk(config) }
  async scan(context: common.UIAbilityContext): Promise<void> {
    const granted = await abilityAccessCtrl.createAtManager().requestPermissionsFromUser(context, ['ohos.permission.ACCESS_BLUETOOTH'])
    if (granted.authResults.some((value: number) => value != 0)) throw new Error('BLUETOOTH_PERMISSION_DENIED')
    this.sdk.onDevice = (device: RingDevice) => console.info(device.deviceId)
    this.sdk.onPacket = (packet: RingPacket) => console.info(packet.kind)
    this.sdk.onError = (error: string) => console.error(error)
    await this.sdk.open(); await this.sdk.startScan()
  }
  async connect(id: string): Promise<void> {
    await this.sdk.connect(id)
    const packets = await this.sdk.request(this.sdk.commands.getBattery())
    console.info(packets[0].values.get('percent')?.toString())
  }
  async close(): Promise<void> { await this.sdk.dispose() }
}
