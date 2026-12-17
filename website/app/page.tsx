import { headers } from "next/headers";
import Content from "./home-content";
import { preferredPlatform } from "./brand-config";
import { localizedMetadata } from "./locale-server";

export const generateMetadata = () => localizedMetadata("/");

export default async function Page() {
  const platform = preferredPlatform((await headers()).get("user-agent") ?? "");
  return <Content initialPlatform={platform} />;
}
