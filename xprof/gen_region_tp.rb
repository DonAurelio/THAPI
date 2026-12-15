require 'yaml'

YAML.load_file(ARGV[0])[:stream_classes].each do |stream_class|
  stream_class[:event_classes].each do |event|
    provider, name = event[:name].split(':')
    puts "TRACEPOINT_EVENT(#{provider}, #{name}, TP_ARGS(), TP_FIELDS())\n\n"
  end
end
