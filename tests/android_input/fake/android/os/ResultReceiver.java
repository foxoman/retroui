package android.os;
public class ResultReceiver {
  public ResultReceiver(Handler h) { }
  public void send(int code, Bundle more) { onReceiveResult(code, more); }
  protected void onReceiveResult(int code, Bundle more) { }
}
