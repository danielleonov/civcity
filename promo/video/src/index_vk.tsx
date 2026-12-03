// Отдельный вход Remotion только для ролика VK Play (Promo3 без адреса сайта): без остальных роликов, которые грузят
// шрифты из Google (у браузера Remotion бывает нет доступа к ним через VPN). Рендер: bash promo/build_v3.sh vk
import React from "react";
import { Composition, registerRoot } from "remotion";
import { Promo3, PROMO3_FRAMES } from "./Promo3";

const RootVK: React.FC = () => (
  <Composition id="Promo3VK" component={Promo3} defaultProps={{ site: false }} durationInFrames={PROMO3_FRAMES} fps={30} width={1920} height={1080} />
);

registerRoot(RootVK);
