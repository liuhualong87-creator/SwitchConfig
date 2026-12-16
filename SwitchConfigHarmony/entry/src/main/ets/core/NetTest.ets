import { socket } from '@kit.NetworkKit';
import { isPrivateIp } from './VrpParser';

export async function testTcpReachable(ip: string, port: number, timeoutMs: number): Promise<boolean> {
  if (!isPrivateIp(ip)) {
    return false;
  }
  let client: socket.TCPSocket | null = null;
  try {
    client = socket.constructTCPSocketInstance();
    const address: socket.NetAddress = {
      address: ip,
      port: port
    };
    const options: socket.TCPConnectOptions = {
      address: address,
      timeout: timeoutMs
    };
    await client.connect(options);
    return true;
  } catch (error) {
    return false;
  } finally {
    if (client !== null) {
      try {
        await client.close();
      } catch (error) {
        console.error('tcp close failed');
      }
    }
  }
}
