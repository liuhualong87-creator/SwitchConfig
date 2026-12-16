import { router } from '@kit.ArkUI';
import { t } from '../common/I18n';
import { Palette, Radius, TextSize, shortTime } from '../common/Theme';
import { AssetRecord, LicenseRecord } from '../common/Models';
import { appDb } from '../common/Store';
import {
  ActionButton, EmptyState, FormInput, PageHeader, SectionTitle, StatusPill
} from '../components/CommonViews';

@Entry
@Component
struct AssetPage {
  @StorageLink('lang') lang: string = 'zh';
  @State assets: AssetRecord[] = [];
  @State licenses: LicenseRecord[] = [];
  @State name: string = '';
  @State model: string = '';
  @State serialNo: string = '';
  @State warranty: string = '';
  @State remark: string = '';
  @State saving: boolean = false;

  aboutToAppear(): void {
    this.load();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2200 });
  }

  private back(): void {
    router.back();
  }

  private async load(): Promise<void> {
    try {
      this.assets = await appDb.listAssets();
      this.licenses = await appDb.listLicenseRecords(20);
    } catch (error) {
      this.assets = [];
      this.licenses = [];
    }
  }

  private async addAsset(): Promise<void> {
    const name = this.name.trim();
    if (name.length === 0) {
      this.toast(t('asset.nameRequired'));
      return;
    }
    this.saving = true;
    try {
      await appDb.addAsset(name, this.model.trim(), this.serialNo.trim(), this.warranty.trim(),
        this.remark.trim());
      this.name = '';
      this.model = '';
      this.serialNo = '';
      this.warranty = '';
      this.remark = '';
      await this.load();
      this.toast(t('common.success'));
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
    this.saving = false;
  }

  private async removeAsset(id: number): Promise<void> {
    try {
      await appDb.deleteAsset(id);
      await this.load();
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private warrantyTone(value: string): string {
    if (value.length < 8) {
      return 'info';
    }
    const today = new Date().toISOString().substring(0, 10);
    if (value.substring(0, 10) < today) {
      return 'danger';
    }
    return 'ok';
  }

  build() {
    Column() {
      PageHeader({
        title: t('asset.title'),
        subtitle: t('asset.subtitle'),
        onBack: () => {
          this.back();
        }
      })

      Scroll() {
        Column({ space: 12 }) {
          Column({ space: 10 }) {
            FormInput({
              label: t('asset.name'),
              placeholder: 'S5720-28X',
              value: this.name,
              required: true,
              onChange: (value: string) => {
                this.name = value;
              }
            })
            FormInput({
              label: t('asset.model'),
              placeholder: 'S5720-28X-SI-AC',
              value: this.model,
              onChange: (value: string) => {
                this.model = value;
              }
            })
            FormInput({
              label: t('asset.serial'),
              placeholder: '2102351XXX',
              value: this.serialNo,
              onChange: (value: string) => {
                this.serialNo = value;
              }
            })
            FormInput({
              label: t('asset.warranty'),
              placeholder: '2027-12-31',
              value: this.warranty,
              onChange: (value: string) => {
                this.warranty = value;
              }
            })
            FormInput({
              label: t('common.note'),
              placeholder: t('common.optional'),
              value: this.remark,
              onChange: (value: string) => {
                this.remark = value;
              }
            })
            ActionButton({
              label: t('common.add'),
              tone: 'primary',
              active: this.name.trim().length > 0 && !this.saving,
              onTap: () => {
                this.addAsset();
              }
            })
          }
          .width('100%')
          .padding(14)
          .borderRadius(Radius.card)
          .backgroundColor(Palette.card)
          .border({ width: 1, color: Palette.border })

          SectionTitle({ text: t('asset.ledger'), hint: this.assets.length.toString() + ' ' + t('common.items') })
          if (this.assets.length === 0) {
            EmptyState({ text: t('asset.empty'), glyph: '▦' })
          } else {
            Column({ space: 8 }) {
              ForEach(this.assets, (asset: AssetRecord) => {
                Row({ space: 8 }) {
                  Column({ space: 3 }) {
                    Text(asset.name + (asset.model.length > 0 ? ' · ' + asset.model : ''))
                      .fontSize(TextSize.small)
                      .fontColor(Palette.text)
                      .fontWeight(FontWeight.Medium)
                      .maxLines(1)
                    Text((asset.serialNo.length > 0 ? asset.serialNo : '-') + ' · ' +
                      (asset.warranty.length > 0 ? asset.warranty : '-'))
                      .fontSize(10)
                      .fontColor(Palette.textFaint)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  StatusPill({ text: t('asset.warranty'), tone: this.warrantyTone(asset.warranty) })
                  Text(t('common.delete'))
                    .fontSize(10)
                    .fontColor(Palette.danger)
                    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                    .borderRadius(5)
                    .backgroundColor('#2A1414')
                    .onClick(() => {
                      this.removeAsset(asset.id);
                    })
                }
                .width('100%')
                .padding(12)
                .borderRadius(Radius.control)
                .backgroundColor(Palette.cardAlt)
                .border({ width: 1, color: Palette.border })
              }, (asset: AssetRecord) => asset.id.toString())
            }
            .width('100%')
          }

          SectionTitle({ text: t('asset.licenses'), hint: this.licenses.length.toString() + ' ' + t('common.items') })
          if (this.licenses.length === 0) {
            EmptyState({ text: t('asset.noLicense'), glyph: '◎' })
          } else {
            Column({ space: 8 }) {
              ForEach(this.licenses, (lic: LicenseRecord) => {
                Row({ space: 8 }) {
                  Column({ space: 3 }) {
                    Text(lic.deviceName.length > 0 ? lic.deviceName : t('bak.noDevice'))
                      .fontSize(TextSize.small)
                      .fontColor(Palette.text)
                      .maxLines(1)
                    Text(t('ins.licenseTotal') + ' ' + lic.total.toString() + ' · ' +
                      t('ins.licenseExpired') + ' ' + lic.expired.toString() + ' · ' +
                      t('ins.licenseExpiring') + ' ' + lic.expiring.toString())
                      .fontSize(10)
                      .fontColor(Palette.textFaint)
                    if (lic.notes.length > 0) {
                      Text(lic.notes)
                        .fontSize(9)
                        .fontColor(Palette.textFaint)
                        .maxLines(2)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Text(shortTime(lic.checkedTime))
                    .fontSize(9)
                    .fontColor(Palette.textFaint)
                }
                .width('100%')
                .padding(12)
                .borderRadius(Radius.control)
                .backgroundColor(Palette.cardAlt)
                .border({ width: 1, color: Palette.border })
              }, (lic: LicenseRecord) => lic.id.toString())
            }
            .width('100%')
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 28 })
        .alignItems(HorizontalAlign.Start)
      }
      .scrollBar(BarState.Off)
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
