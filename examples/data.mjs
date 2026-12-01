/** Self-authored small synthetic inputs. Not observed weather or field measurements. */
export function climateDocument(format='CDF-2') {
  const values=Array.from({length:24},(_,i)=>400+i*10);values[5]=-999;
  return {
    format,
    dimensions:[{name:'time',length:2,unlimited:true},{name:'latitude',length:3},{name:'longitude',length:4}],
    attributes:[{name:'title',text:'MoonCDF synthetic gridded temperature example'}],
    variables:[
      {name:'time',dtype:'f8',dimensions:['time'],attributes:[{name:'units',text:'hours since 2026-12-01 00:00:00'},{name:'calendar',text:'standard'}],values:[0,6]},
      {name:'latitude',dtype:'f8',dimensions:['latitude'],attributes:[{name:'units',text:'degrees_north'}],values:[50,40,30]},
      {name:'longitude',dtype:'f8',dimensions:['longitude'],attributes:[{name:'units',text:'degrees_east'}],values:[100,110,120,130]},
      {name:'temperature',dtype:'i2',dimensions:['time','latitude','longitude'],attributes:[
        {name:'_FillValue',dtype:'i2',values:[-999]},
        {name:'scale_factor',dtype:'f8',values:[0.1]},
        {name:'add_offset',dtype:'f8',values:[0]},
        {name:'valid_range',dtype:'i2',values:[-1000,1000]},
        {name:'units',text:'degC'}
      ],values}
    ]
  };
}

export function stationDocument(format='CDF-5') {
  return {
    format,
    dimensions:[{name:'time',length:2,unlimited:true},{name:'station',length:2}],
    attributes:[{name:'title',text:'MoonCDF synthetic station log'}],
    variables:[
      {name:'station_id',dtype:format==='CDF-5'?'u8':'i4',dimensions:['station'],values:format==='CDF-5'?['9007199254740993','18446744073709551615']:[101,102]},
      {name:'time',dtype:'f8',dimensions:['time'],attributes:[{name:'units',text:'hours since 2026-12-01'}],values:[0,1]},
      {name:'quality',dtype:'i1',dimensions:['time'],values:[1,2]},
      {name:'temperature',dtype:'i2',dimensions:['time','station'],attributes:[{name:'_FillValue',dtype:'i2',values:[-999]}],values:[100,110,120,130]}
    ]
  };
}
