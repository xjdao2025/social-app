import React from 'react'
import {Pressable, View} from 'react-native'
import {Image} from 'expo-image'
import {msg, Trans} from '@lingui/macro'
import {useLingui} from '@lingui/react'
import {useRequest} from 'ahooks'

import {extractAssetUrl} from '#/lib/extractAssetUrl'
import {HomeHeaderLayoutMobile} from '#/view/com/home/HomeHeaderLayoutMobile'
import {atoms as a, useTheme} from '#/alf'
import {ButtonText} from '#/components/Button'
import * as Layout from '#/components/Layout'
import {Link} from '#/components/Link'
import {Text} from '#/components/Typography'
import server from '#/server'

const RICE_EXCHANGE_URL = 'https://rice.airesearchs.com'
const RICE_EXCHANGE_SANDBOX_URL = `${RICE_EXCHANGE_URL}/sandbox.html`

function RiceExchangePilot() {
  const {_} = useLingui()
  const t = useTheme()
  const marketLabel = _(msg`进入正式集市`)
  const sandboxLabel = _(msg`进入演练集市`)

  return (
    <View
      style={[
        a.p_md,
        a.gap_sm,
        a.rounded_md,
        a.border,
        t.atoms.bg,
        t.atoms.border_contrast_low,
      ]}>
      <Text style={[a.text_lg, a.font_bold]}>
        <Trans>稻米互助兑换（试点）</Trans>
      </Text>
      <Text style={[a.text_sm, t.atoms.text_contrast_medium]}>
        <Trans>
          用稻米兑换在地物产，按农人设定的比例查看积分抵扣与运费分摊。
        </Trans>
      </Text>
      <View style={[a.flex_row, a.flex_wrap, a.gap_sm]}>
        <Link
          label={marketLabel}
          to={RICE_EXCHANGE_URL}
          size="small"
          variant="solid"
          color="primary">
          <ButtonText>{marketLabel}</ButtonText>
        </Link>
        <Link
          label={sandboxLabel}
          to={RICE_EXCHANGE_SANDBOX_URL}
          size="small"
          variant="outline"
          color="secondary">
          <ButtonText>{sandboxLabel}</ButtonText>
        </Link>
      </View>
      <Text style={[a.text_sm, t.atoms.text_contrast_medium]}>
        <Trans>演练集市首次登录赠送 500 演练稻米，无需真实付款。</Trans>
      </Text>
    </View>
  )
}

export default function ApplicationsScreen() {
  const {data} = useRequest(async () => server.dao('POST /app/list'))
  const apps = Array.isArray(data) ? data : []
  const hasRiceExchange = apps.some(app => {
    const link = app.link?.replace(/\/$/, '')
    return link === RICE_EXCHANGE_URL || link === RICE_EXCHANGE_SANDBOX_URL
  })

  return (
    <Layout.Screen testID="ApplicationsScreen">
      <HomeHeaderLayoutMobile tabBarAnchor={null} transparent noBottomBorder />
      <Layout.Center style={{flex: 1, backgroundColor: 'white'}}>
        <View
          style={{
            position: 'relative',
            top: 52,
            padding: 16,
            gap: 24,
            paddingBottom: 58 + 12,
          }}>
          {!hasRiceExchange && <RiceExchangePilot />}
          {apps.map(app => {
            return (
              <View
                key={app.appId}
                style={{
                  display: 'flex',
                  flexDirection: 'row',
                  justifyContent: 'space-between',
                  alignItems: 'center',
                  gap: 10,
                }}>
                <Image
                  source={{uri: extractAssetUrl(app.logo)}}
                  style={{width: 60, height: 60, borderRadius: 12}}
                />
                <View style={{flex: 1, gap: 10}}>
                  <Text style={{fontSize: 16, fontWeight: 500}}>
                    {app.name}
                  </Text>
                  <Text style={{fontSize: 12, color: '#6F869F'}}>
                    {app.desc}
                  </Text>
                </View>

                <Pressable
                  accessibilityRole="button"
                  style={{
                    width: 52,
                    height: 30,
                    borderRadius: 15,
                    backgroundColor: '#F1F3F5',
                    display: 'flex',
                    flexDirection: 'row',
                    justifyContent: 'center',
                    alignItems: 'center',
                  }}
                  onPress={() => {
                    window.open(app.link, '_blank')
                  }}>
                  <Text style={{fontSize: 14, color: '#42576C'}}>前往</Text>
                </Pressable>
              </View>
            )
          })}
        </View>
      </Layout.Center>
    </Layout.Screen>
  )
}
