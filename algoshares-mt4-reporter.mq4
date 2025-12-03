//+------------------------------------------------------------------+
//|                                            AGS_TradeReporter.mq4 |
//|                                       Copyright 2025, AlgoShares |
//|                                       https://www.algoshares.net |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, AlgoShares"
#property link      "https://www.algoshares.net"
#property version   "1.00"
#property strict

extern int HoursBack = 24;        // How many hours of closed trades & operations to include
extern bool IsCentAccount = false; // Whether values should be divided by 100

#define LPDWORD DWORD&
#define DWORD uint

#import "shell32.dll"
   int ShellExecuteW(int hwnd, string lpOperation, string lpFile, string lpParameters, string lpDirectory, int nShowCmd);
#import

// AGS Specific settings
string API_HOST = "http://xx.xx.xx.xx:xxxx";
int SEND_INTERVAL = 60; // seconds
datetime lastSendTime = 0;

// Fallback for old MT4 builds where OP_BALANCE is not defined
#ifndef OP_BALANCE
   #define OP_BALANCE 6
#endif

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
//--- create timer
   EventSetTimer(60);
//---
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
//--- destroy timer
   EventKillTimer();
   
  }

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
  {
//---
   if (TimeCurrent() - lastSendTime >= SEND_INTERVAL)
   {
      SendSnapshot();
      lastSendTime = TimeCurrent();
   }
  }

//+------------------------------------------------------------------+
//| Timer function                                                   |
//+------------------------------------------------------------------+
void OnTimer()
  {
//---
   
  }
//+------------------------------------------------------------------+

double Scale(double value)
{
    if(IsCentAccount)
        return value / 100.0;
    return value;
}

void SendSnapshot()
{
   string json = "{";

   json += "\"account\":" + IntegerToString(AccountNumber()) + ",";
   json += "\"timestamp\":" + IntegerToString(TimeCurrent()) + ",";
   
   json += "\"open_trades\":" + GetOpenTradesJson() + ",";
   json += "\"closed_trades\":" + GetClosedTradesJson() + ",";
   json += "\"operations\":" + GetOperationsJson();

   json += "}";

   SendToAPI(json);
}

string GetOpenTradesJson()
{
   string json = "[";
   int total = OrdersTotal();
   int count = 0;

   for(int i=0; i<total; i++)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
      {
         if(count > 0) json += ",";
         json += BuildOrderJson();
         count++;
      }
   }

   json += "]";
   return json;
}

string GetClosedTradesJson()
{
   datetime since = TimeCurrent() - HoursBack * 3600;
   int total = OrdersHistoryTotal();
   string json = "[";
   int count = 0;

   for(int i=0; i<total; i++)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_HISTORY))
      {
         if(OrderCloseTime() < since) continue;

         if(count > 0) json += ",";
         json += BuildOrderJson();
         count++;
      }
   }

   json += "]";
   return json;
}

string GetOperationsJson()
{
   datetime since = TimeCurrent() - HoursBack * 3600;
   int total = OrdersHistoryTotal();
   string json = "[";
   int count = 0;

   for(int i=0; i<total; i++)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_HISTORY))
      {
         // MT4 balance ops
         if(OrderType() != OP_BALANCE)
            continue;

         if(OrderCloseTime() < since)
            continue;

         if(count > 0) json += ",";
         json += BuildOperationJson();
         count++;
      }
   }

   json += "]";
   return json;
}

string BuildOrderJson()
{
   return StringFormat(
      "{\"ticket\":%d,\"symbol\":\"%s\",\"type\":%d,\"lots\":%f,"
      "\"open_price\":%f,\"close_price\":%f,\"profit\":%f,"
      "\"commission\":%f,\"swap\":%f,"
      "\"open_time\":%d,\"close_time\":%d,"
      "\"sl\":%f,\"tp\":%f,\"comment\":\"%s\"}",

      OrderTicket(),
      OrderSymbol(),
      OrderType(),
      Scale(OrderLots()),
      OrderOpenPrice(),
      OrderClosePrice(),
      Scale(OrderProfit()),
      Scale(OrderCommission()),
      Scale(OrderSwap()),
      OrderOpenTime(),
      OrderCloseTime(),
      OrderStopLoss(),
      OrderTakeProfit(),
      OrderComment()
   );
}

string BuildOperationJson()
{
   return StringFormat(
      "{\"ticket\":%d,\"time\":%d,\"amount\":%f,\"comment\":\"%s\"}",
      OrderTicket(),
      OrderCloseTime(),
      Scale(OrderProfit()),
      OrderComment()
   );
}

void SendToAPI(string json)
{
    string tempPath = "snapshot.json";
    int handle = FileOpen(tempPath, FILE_WRITE|FILE_TXT);
    FileWrite(handle, json);
    FileClose(handle);

    // Path to curl.exe
    string curlPath = "C:\\Windows\\System32\\curl.exe";

    // Target URL
    string url = API_HOST + "/ReceiveTradeData";

    // Prepare the JSON payload as a POST parameter
    string postData = "-X POST " + url + " -H \"Content-Type: application/json\" -d @\"" + tempPath + "\"";

    Print("Sending JSON via curl: " + json);
    Print("Command: " + postData);

    // Execute curl
    int result = ShellExecuteW(0, "open", curlPath, postData, TerminalInfoString(TERMINAL_DATA_PATH) + "\\MQL4\\Files\\", 0);

    if(result <= 32)
        Print("Curl execution failed! Error code: ", result);
    else
        Print("Curl executed successfully, result code: ", result);
}

/*void SendHeartBeat()
{
   Print("Testing starting through curl");
   string batchFilePath = "C:\\Windows\\System32\\curl.exe";
   string req = "-X GET " + API_HOST + "/Heartbeat -H \"header\"";  
   int result = ShellExecuteW(0, "open", batchFilePath, req, "", 0);
   Print("Testing done through curl: " + result);
}*/
